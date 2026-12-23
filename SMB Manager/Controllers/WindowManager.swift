import SwiftUI
import AppKit

class WindowManager {
	static let shared = WindowManager()
	
	private var addConnectionWindowController: NSWindowController?
	private var preferencesWindowController: NSWindowController?
	
	func showAddConnection(manager: SMBManager) {
		// 修正：每次開啟都重建視窗，確保輸入欄是乾淨的初始狀態（不會殘留上次輸入的內容）
		let window = NSWindow(
			contentRect: NSRect(x: 0, y: 0, width: 400, height: 180),
			styleMask: [.titled, .closable, .fullSizeContentView],
			backing: .buffered, defer: false
		)
		window.center()
		window.isReleasedWhenClosed = false
		// 修正：注入指向這個視窗的關閉閉包，不再依賴 NSApp.keyWindow（視窗非 key 時會失效）
		let contentView = AddConnectionView(manager: manager, onClose: { [weak window] in
			window?.close()
		})
		window.contentView = NSHostingView(rootView: contentView)
		addConnectionWindowController = NSWindowController(window: window)
		
		addConnectionWindowController?.window?.makeKeyAndOrderFront(nil)
		NSApp.activate(ignoringOtherApps: true) // 關鍵：強制讓 App 取得焦點移至最前端
	}
	
	func showPreferences(manager: SMBManager) {
		// 修正：每次開啟都重建視窗，確保編輯暫存狀態被重置
		let window = NSWindow(
			contentRect: NSRect(x: 0, y: 0, width: 550, height: 400),
			styleMask: [.titled, .closable, .fullSizeContentView],
			backing: .buffered, defer: false
		)
		window.center()
		window.isReleasedWhenClosed = false
		let contentView = PreferencesView(manager: manager)
		window.contentView = NSHostingView(rootView: contentView)
		preferencesWindowController = NSWindowController(window: window)
		
		preferencesWindowController?.window?.makeKeyAndOrderFront(nil)
		NSApp.activate(ignoringOtherApps: true) // 關鍵：強制讓 App 取得焦點移至最前端
	}
}