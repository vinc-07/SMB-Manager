//
//  Language.swift
//  SMB Manager
//
//  Created by Vincent Lu on 2026/6/13.
//

import Foundation

// 語系金鑰：改用列舉取代裸字串，打錯字在編譯期就能被發現
enum LanguageKey: String {
	case addConnection
	case favorites
	case noFavorites
	case currentConnections
	case noConnections
	case preferences
	case quit
	case enterURL
	case connect
	case cancel
	case language
	case general
	case edit
	case del
	case addFavorite
	case editFavorite
	case displayName
	case save
	case disconnectFailed
	case mountNotFound
	case ok
}

// 統一管理的語系參數表 (Localization Dictionary)
struct MenuLocalization {
	// 目前介面語言（供 AppKit Alert 等非 SwiftUI 場景讀取）
	static var currentLanguage: String {
		UserDefaults.standard.string(forKey: "selectedLanguage") ?? "zh-Hant"
	}
	
	private static let table: [LanguageKey: [String: String]] = [
		.addConnection: ["zh-Hant": "新增連線...", "en": "Add Connection..."],
		.favorites: ["zh-Hant": "常用清單", "en": "Favorites"],
		.noFavorites: ["zh-Hant": "(無常用項目)", "en": "(No Favorites)"],
		.currentConnections: ["zh-Hant": "當前連線清單", "en": "Current Connections"],
		.noConnections: ["zh-Hant": "(無其他連線)", "en": "(No Other Connections)"],
		.preferences: ["zh-Hant": "偏好設定...", "en": "Preferences..."],
		.quit: ["zh-Hant": "退出", "en": "Quit"],
		.enterURL: ["zh-Hant": "輸入 SMB 連線網址", "en": "Enter SMB Connection URL"],
		.connect: ["zh-Hant": "連線", "en": "Connect"],
		.cancel: ["zh-Hant": "取消", "en": "Cancel"],
		.language: ["zh-Hant": "介面語言", "en": "Interface Language"],
		.general: ["zh-Hant": "一般", "en": "General"],
		.edit: ["zh-Hant": "編輯", "en": "Edit"],
		.del: ["zh-Hant": "刪除", "en": "Delete"],
		.addFavorite: ["zh-Hant": "新增常用項目", "en": "Add Favorite"],
		.editFavorite: ["zh-Hant": "修改常用項目", "en": "Edit Favorite"],
		.displayName: ["zh-Hant": "顯示名稱(必填)", "en": "Display Name (required)"],
		.save: ["zh-Hant": "儲存", "en": "Save"],
		.disconnectFailed: ["zh-Hant": "斷開連線失敗", "en": "Failed to disconnect"],
		.mountNotFound: ["zh-Hant": "找不到對應的掛載點", "en": "Mount point not found"],
		.ok: ["zh-Hant": "確定", "en": "OK"]
	]
	
	// 安全讀取文字的輔助函式，若找不到則回傳空字串
	static func text(for key: LanguageKey, lang: String) -> String {
		return table[key]?[lang] ?? ""
	}
}