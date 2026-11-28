//
//  NerdlyApp.swift
//  Nerdly
//
//  Created by Fort on 18/05/2025.
//

import SwiftUI
import SuperwallKit

@main
struct NerdlyApp: App {
    
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    @StateObject private var nav = AppNavigationManager()
    @StateObject private var authManager = AuthManager()
    @StateObject private var profileStore = ProfileStore.shared
    @StateObject private var noteManager = NoteManager()
    
    let purchaseController = RCPurchaseController()

    // MARK: - Init
    init() {
        configureRevenueCat()
        configureSuperwall()
        purchaseController.syncSubscriptionStatus()
    }
    
    var body: some Scene {
        WindowGroup {
            Group {
                if authManager.isShowingSplash {
                    SplashScreen()
                } else if !authManager.isAuthenticated || !authManager.hasCompletedOnboarding {
                    if authManager.shouldShowWelcome {
                        WelcomeScreen()
                    } else {
                        AuthenticationView()
                    }
                } else {
                    NavigationStack(path: $nav.path) {
                        Home()
                            .navigationDestination(for: AppRoute.self) { route in
                                switch route {
                                case .home: Home()
                                case .login: AuthenticationView()
                                case .settingsPage: SettingsPage()
                                case .editProfile: EditProfile()
                                }
                            }
                    }
                }
            }
            .navigationBarBackButtonHidden(true)
            .environmentObject(nav)
            .environmentObject(authManager)
            .environmentObject(profileStore)
            .environmentObject(noteManager)
        }
    }
    
    private func configureSuperwall() {
        Superwall.configure(
            apiKey: AppConfig.superwallAPIKey,
            purchaseController: purchaseController
        )
    }
}
