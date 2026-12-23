import Foundation
import AppKit
import Combine

struct SMBItem: Identifiable, Codable, Equatable {
	var id = UUID()
	var displayName: String
	var url: String
}

class SMBManager: ObservableObject {
	@Published var favoriteList: [SMBItem] = [] {
		didSet { saveFavorites() }
	}
	// 儲存「標準化且不含帳密」的遠端完整 URL 字串（已去重），比對更精準
	@Published var connectedVolumes: [String] = []
	
	// 用來管理非同步工作，避免重複執行
	private var updateTask: Task<Void, Never>?
	
	init() {
		loadFavorites()
		updateConnectedVolumes()
		
		// 監聽系統掛載/卸載通知，自動更新連線狀態
		NSWorkspace.shared.notificationCenter.addObserver(
			self,
			selector: #selector(volumeDidChange),
			name: NSWorkspace.didMountNotification,
			object: nil
		)
		NSWorkspace.shared.notificationCenter.addObserver(
			self,
			selector: #selector(volumeDidChange),
			name: NSWorkspace.didUnmountNotification,
			object: nil
		)
	}
	
	// 確保移除監聽器，避免記憶體洩漏
	deinit {
		NSWorkspace.shared.notificationCenter.removeObserver(self)
	}
	
	@objc private func volumeDidChange() {
		updateConnectedVolumes()
	}
	
	// 非同步處理（I/O 密集型操作），避免卡死主執行緒 (UI Live Lock)
	func updateConnectedVolumes() {
		updateTask?.cancel() // 取消上一次尚未完成的檢查
		
		updateTask = Task {
			let keys: [URLResourceKey] = [.volumeURLKey, .volumeURLForRemountingKey]
			guard let mounts = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: []) else { return }
			
			var smbMounts: [String] = []
			
			for url in mounts {
				// 檢查 Task 是否已被取消
				if Task.isCancelled { return }
				
				do {
					let values = try url.resourceValues(forKeys: [.volumeURLForRemountingKey])
					// 確保這是 SMB 網路磁碟機
					if let remountURL = values.volumeURLForRemounting, remountURL.scheme == "smb" {
						// 儲存經過安全處理（抹除密碼）的完整遠端 URL，例如 smb://nas.local/Public
						let safeURL = sanitizeURL(remountURL.absoluteString)
						// 修正：同一個 share 可能同時掛載多次，去重避免選單出現重複項目與 ForEach ID 衝突
						if !smbMounts.contains(safeURL) {
							smbMounts.append(safeURL)
						}
					}
				} catch {
					// 忽略讀取失敗的本機硬碟或其他系統專用掛載點
					continue
				}
			}
			
			// 修正：寫入前再次確認未被取消，避免舊工作的結果覆蓋新結果
			guard !Task.isCancelled else { return }
			
			// 回到主執行緒更新 UI 狀態
			await MainActor.run {
				self.connectedVolumes = smbMounts
			}
		}
	}
	
	// 呼叫 macOS 底層 SMB 連線
	func connect(urlString: String) {
		// 修正：先嘗試直接解析；失敗時才對不合法字元做百分比編碼，
		// 避免對已編碼的 URL 造成 double-encoding（例如 %20 變成 %2520）
		guard let url = normalizedSMBURL(urlString) else { return }
		
		// 使用 NSWorkspace 開啟 smb:// URL，系統會自動彈出原生連線驗證視窗
		NSWorkspace.shared.open(url)
	}
	
	// 斷開連線 (Unmount)；失敗時以 Alert 通知使用者
	func disconnect(remoteURL: String) {
		let targetURL = sanitizeURL(remoteURL)
		
		Task {
			let keys: [URLResourceKey] = [.volumeURLKey, .volumeURLForRemountingKey]
			guard let mounts = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: []) else { return }
			
			// 動態尋找系統中對應這個遠端 URL 的本地掛載點
			var localMountURL: URL? = nil
			for url in mounts {
				if let values = try? url.resourceValues(forKeys: [.volumeURLForRemountingKey]),
				   let remountURL = values.volumeURLForRemounting,
				   sanitizeURL(remountURL.absoluteString) == targetURL {
					localMountURL = url
					break
				}
			}
			
			// 如果找到了正確的本地掛載路徑，則執行彈出
			if let urlToUnmount = localMountURL {
				do {
					try await NSWorkspace.shared.unmountAndEjectDevice(at: urlToUnmount)
					// 成功後，更新狀態
					self.updateConnectedVolumes()
				} catch {
					// 修正：LSUIElement App 沒有主視窗，失敗時不能只印 print，需主動通知使用者
					showAlert(for: .disconnectFailed, informative: error.localizedDescription)
				}
			} else {
				showAlert(for: .mountNotFound, informative: remoteURL)
			}
		}
	}
	
	// 以「完整且乾淨的 URL」進行精準比對，徹底解決同名資料夾（例如都叫 Public）
	// 或 macOS 自動改名（Public-1）的誤判問題
	func isConnected(url: String) -> Bool {
		let cleanURL = sanitizeURL(url)
		return connectedVolumes.contains(cleanURL)
	}
	
	// MARK: - UserDefaults 儲存
	
	private func saveFavorites() {
		if let encoded = try? JSONEncoder().encode(favoriteList) {
			UserDefaults.standard.set(encoded, forKey: "SMB_Favorites")
		}
	}
	
	private func loadFavorites() {
		if let data = UserDefaults.standard.data(forKey: "SMB_Favorites"),
		   let decoded = try? JSONDecoder().decode([SMBItem].self, from: data) {
			self.favoriteList = decoded
		}
	}
	
	// MARK: - URL 處理
	
	// 建立可用的 SMB URL：先嘗試直接解析；失敗時（例如含中文、空格）再對不合法字元
	// 進行百分比編碼。編碼前先還原既有編碼，避免 double-encoding。
	private func normalizedSMBURL(_ urlString: String) -> URL? {
		if let url = URL(string: urlString), url.scheme == "smb" {
			return url
		}
		
		// RFC 3986 中 URL 允許直接出現的字元（unreserved + reserved + %）
		let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~:/?#[]@!$&'()*+,;=%")
		let decoded = urlString.removingPercentEncoding ?? urlString
		guard let encoded = decoded.addingPercentEncoding(withAllowedCharacters: allowed),
			  let url = URL(string: encoded),
			  url.scheme == "smb" else { return nil }
		return url
	}
	
	// 核心過濾器：移除 URL 中的帳號與密碼 (例如 smb://user:pass@server -> smb://server)
	// 修正：不再「解碼後重編碼」（可能改變 %2B 等字元的語意），改為组件化解析；
	// 解析失敗時以字串方式抹除 user:pass@ 區段，確保任何情況下都不外洩帳密
	func sanitizeURL(_ urlString: String) -> String {
		if var components = URLComponents(string: urlString) {
			// 沒有帳密時直接回傳原字串，避免重新組裝造成格式差異
			guard components.user != nil || components.password != nil else { return urlString }
			components.user = nil
			components.password = nil
			return components.string ?? stripCredentials(urlString)
		}
		return stripCredentials(urlString)
	}
	
	// 降級處理：從無法解析的 URL 字串中移除 "user[:pass]@" 區段
	private func stripCredentials(_ urlString: String) -> String {
		guard let schemeEnd = urlString.range(of: "://") else { return urlString }
		var authority = urlString[schemeEnd.upperBound...]
		guard let at = authority.firstIndex(of: "@") else { return urlString }
		// "@" 必須出現在第一個 "/" 之前才視為帳密區段，避免誤砍路徑中的 "@"
		let head = authority[..<at]
		guard !head.contains("/") else { return urlString }
		authority = authority[authority.index(after: at)...]
		return String(urlString[..<schemeEnd.upperBound]) + String(authority)
	}
	
	// MARK: - 使用者提示
	
	// 顯示警告 Alert（LSUIElement App 無 Dock 圖示，需主動取得焦點才能被看見）
	private func showAlert(for key: LanguageKey, informative: String) {
		Task { @MainActor in
			let lang = MenuLocalization.currentLanguage
			NSApp.activate(ignoringOtherApps: true)
			let alert = NSAlert()
			alert.messageText = MenuLocalization.text(for: key, lang: lang)
			alert.informativeText = informative
			alert.alertStyle = .warning
			alert.addButton(withTitle: MenuLocalization.text(for: .ok, lang: lang))
			alert.runModal()
		}
	}
}