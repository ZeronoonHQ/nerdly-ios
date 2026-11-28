//
//  ConfigureRevenueCat.swift
//  Nerdly
//
//  Created by Fort on 16/05/2025.
//

import Foundation
import Supabase
import RevenueCat

/// Configures RevenueCat synchronously at launch, before anything touches `Purchases.shared` (it used to be configured
/// in a background Task while Home and the Superwall sync could already be calling it).
func configureRevenueCat() {
    #if DEBUG
    Purchases.logLevel = .debug
    #else
    Purchases.logLevel = .warn
    #endif
    // the stored session (if any) identifies the user; otherwise RevenueCat starts anonymous and logIn follows sign-in
    Purchases.configure(withAPIKey: AppConfig.revenueCatAPIKey, appUserID: supabase.auth.currentUser?.id.uuidString)
}

/// Ties purchases to the signed-in Supabase user.
func logInPurchases(_ userID: UUID) async {
    guard Purchases.isConfigured, Purchases.shared.appUserID != userID.uuidString else { return }
    do {
        _ = try await Purchases.shared.logIn(userID.uuidString)
    } catch {
        print("RevenueCat logIn failed: \(error.localizedDescription)")
    }
}

func logOutPurchases() async {
    guard Purchases.isConfigured, !Purchases.shared.isAnonymous else { return }
    _ = try? await Purchases.shared.logOut()
}
