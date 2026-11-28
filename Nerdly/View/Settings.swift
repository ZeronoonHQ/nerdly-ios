//
//  Settings.swift
//  Nerdly
//
//  Created by Fort on 19/05/2025.
//

import SwiftUI
import RevenueCat
import Supabase
import RevenueCatUI
import SuperwallKit

@available(iOS 16.0, *)
struct SettingsView: View {
    @State private var isAuthenticated = false
    @EnvironmentObject var navigationManager: AppNavigationManager
    @State private var notUsed = false
    

    var body: some View {
        NavigationStack {
            if isAuthenticated {
                SettingsContent(showSettingsModal: $notUsed)
            } else {
                UnauthenticatedView()
                    .onAppear {
//                        navigationManager.resetToLogin()
                    }
            }
        }
        .task {
            await checkAuthenticationStatus()
        }
    }

    private func checkAuthenticationStatus() async {
        do {
            let session = try await supabase.auth.session
            await MainActor.run {
                isAuthenticated = (session.user != nil)
            }
        } catch {
            print("Error checking authentication: \(error.localizedDescription)")
            isAuthenticated = false
        }
    }
}

@available(iOS 16.0, *)
struct SettingsContent: View {
    @State private var isPro = false
    @State private var showPaywall = false
    @EnvironmentObject var navigationManager: AppNavigationManager
    @EnvironmentObject var authManager: AuthManager
    @State private var navOut = false
    @Binding var showSettingsModal: Bool
    
    var body: some View {
        
        ZStack{
            
            AppColors.thirdColor
            
            
            VStack(spacing: 20) {
                            UserProfileSection()
                
                if !isPro {
                    ProUpgradeSection(showPaywall: $showPaywall)
                }
                
                if isPro {
                    ProUserSection()
                }
                
                MenuLinks(showSettingsModal: $showSettingsModal)
                
                
                Button(action: {
                    
                    showSettingsModal.toggle()
                    
                    Task {
                        await authManager.signOut()
                                           Home.globalProfiles = []
                        
                        await MainActor.run {
                            //                        navigationManager.push("Login")
                            //                                navOut = true
                        }
                    }
                    
                }) {
                    Text("Log Out")
                        .foregroundColor(.red)
                        .fontWeight(.medium)
                }
                .background(NavigationLink("", destination: AuthenticationView(), isActive: $navOut))
                
                HStack(spacing: 15){
                    
                    Link("Privacy Policy", destination: AppConfig.privacyPolicyURL)
                        .settingsLinkStyle()
                    
                    Link("Terms of Use", destination: AppConfig.termsURL)
                        .settingsLinkStyle()
                    
                }.padding(.top, 20)
                
                
                
                
            }
            .padding()
            .frame(maxWidth: .infinity)
            .task {
                isPro = await isProUser()
            }
            .fullScreenCover(isPresented: $showPaywall) {
                PaywallView()
            }
        }
    }

    private func isProUser() async -> Bool {
        do {
            let customerInfo = try await Purchases.shared.customerInfo()
            return customerInfo.entitlements.all["pro"]?.isActive ?? false
        } catch {
            print("Error fetching subscription status: \(error.localizedDescription)")
            return false
        }
    }
}

struct UserProfileSection: View {
    
    let email = supabase.auth.currentUser?.email
    
    var body: some View {
        ForEach(Home.globalProfiles) { profile in
            VStack {
                if let url = URL(string: profile.avatarUrl) {
                    AsyncImage(url: url) { image in
                        image.resizable()
                    } placeholder: {
                        Image(systemName: "person.fill")
                            .resizable()
                            .foregroundStyle(.gray)
                    }
                    .frame(width: 60, height: 60)
                    .clipShape(Circle())
                } else {
                    Image(systemName: "person.fill")
                        .resizable()
                        .frame(width: 60, height: 60)
                        .clipShape(Circle())
                }
                Text(profile.displayName ?? "")
                    .font(.custom("BreeSerif-Regular", size: 20))
                    .foregroundColor(Color("primaryColor"))
                
                Text(email ?? "Guest User")
                    .font(.custom("BreeSerif-Regular", size: 13))
                    .foregroundColor(Color("primaryColor").opacity(0.7))
                

            }.padding(.top, 15)
        }
    }
}

struct ProUpgradeSection: View {
    @Binding var showPaywall: Bool

    var body: some View {
        ZStack {
                RoundedRectangle(cornerRadius: 21)
                    .frame(height: 125.35)
                    .padding()
                    .foregroundStyle(AppColors.primaryColor)
                HStack {
                    VStack(alignment: .leading) {
                        Text("Go Pro")
                            .font(.custom("BreeSerif-Regular", size: 20))
                            .foregroundStyle(.white)
                            .padding(.bottom, 2)
                        Text("Get access to exclusive features by going pro today!")
                            .font(.custom("BreeSerif-Regular", size: 15))
                            .foregroundStyle(.white)
                        
                    }
                    
                    
                    Button(action: {
                        Superwall.shared.register(placement: "campaign_trigger")
                    }) {
                        HStack(spacing: 8) {
                            Text("Go Pro")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(AppColors.primaryColor)
                        }
                        .padding(.vertical, 10)
                        .padding(.horizontal, 20)
                        .background(AppColors.cardBackground)
                        .cornerRadius(20)
                        
                        
                    }
                    
                }
                .padding(50)
                        }
    }
}


struct ProUserSection: View {

    var body: some View {
        ZStack {
                RoundedRectangle(cornerRadius: 21)
                    .frame(height: 125.35)
                    .padding()
                    .foregroundStyle(AppColors.primaryColor)
                HStack {
                    
                    Image(systemName: "crown")
                        .resizable()
                        .frame(width: 50, height: 40, alignment: .leading)
                        .foregroundStyle(Color.white)
                        .padding(.trailing, 15)
                    
                    VStack(alignment: .leading) {
                        Text("You Are a Pro User")
                            .font(.custom("BreeSerif-Regular", size: 20))
                            .foregroundStyle(Color.white)
                            .padding(.bottom, 2)
                        Text("Thank You For Supporting This Project")
                            .font(.custom("BreeSerif-Regular", size: 15))
                            .foregroundStyle(Color.white)
                    }
                }
                .padding(50)
                        }
    }
}


struct MenuLinks: View {
    @EnvironmentObject var navigationManager: AppNavigationManager
    @Binding var showSettingsModal: Bool

    // New state for controlling the actual sheet content
    @State private var showRealSettingsModal = false
    @State private var activeSheet: ActiveSheet?

    // Enum to determine which sheet to show
    private enum ActiveSheet: Identifiable {
        case settings, editProfile

        var id: String {
            switch self {
            case .settings: return "settings"
            case .editProfile: return "editProfile"
            }
        }
    }

    private let menuItems: [(title: String, icon: String, destination: String)] = [
        ("Support & Feedback", "envelope", "SupportView"),
        ("Settings", "gearshape", ".settingsPage"),
        ("Account Details", "person", ".editProfile")
    ]

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                RoundedRectangle(cornerRadius: 25)
                    .stroke(AppColors.primaryColor, lineWidth: 1)
                    .frame(width: geometry.size.width * 0.9, height: 235)
                    .foregroundStyle(AppColors.lightGray)

                VStack(spacing: 10) {
                    ForEach(menuItems, id: \.title) { item in
                        Button(action: {
                            if item.title == "Support & Feedback" {
                                sendEmail(to: "Info@Zeronoon.com")
                            } else if item.title == "Account Details" {
                                activeSheet = .editProfile
                            } else if item.title == "Settings" {
                                activeSheet = .settings
                            }
                        }) {
                            menuRow(item: item, width: geometry.size.width)
                        }

                    }
                }
                .padding(.horizontal, 50)
            }
            .sheet(item: $activeSheet) { sheet in
                Group {
                    switch sheet {
                    case .settings:
                        SettingsPage()
                    case .editProfile:
                        EditProfile()
                    }
                }
                .presentationDragIndicator(.visible)
                .presentationDetents([.fraction(0.9), .large])
                .presentationCornerRadius(50)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func menuRow(item: (title: String, icon: String, destination: String), width: CGFloat) -> some View {
        VStack {
            HStack {
                Image(systemName: item.icon)
                    .foregroundStyle(AppColors.primaryColor)
                    .frame(width: 35, height: 35)
                    .background()
                    .clipShape(RoundedRectangle(cornerRadius: 25))
                    .padding(.trailing, 8)

                Text(item.title)
                    .foregroundStyle(AppColors.primaryColor)
                    .font(.custom("BreeSerif-Regular", size: 15))

                Spacer()

                Image(systemName: "arrow.right")
                    .foregroundStyle(AppColors.primaryColor)
            }
            .padding(.vertical, 8)

            Divider()
                .overlay(AppColors.primaryColor)
                .frame(width: width * 0.7, height: 1)
        }
    }

    private func sendEmail(to email: String) {
        let subject = "Support Request"
        let body = "Hello, I need support with..."
        let emailString = "mailto:\(email)?subject=\(subject)&body=\(body)"
        
        if let url = URL(string: emailString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)!), UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        } else {
            print("Mail app is not available.")
        }
    }
}







struct SupportView: View {
    var body: some View {
        Text("Support Page")
            .navigationTitle("Support & Feedback")
    }
}


extension View {
    func settingsLinkStyle() -> some View {
        self.font(.system(size: 10))
            .foregroundColor(.gray)
            .fontWeight(.medium)
    }
}

//struct CustomButton: View {
//    let title: String
//    let action: () -> Void
//
//    var body: some View {
//        Button(action: action) {
//            Text(title)
//                .frame(maxWidth: .infinity, minHeight: 60)
//                .background(Color.red)
//                .foregroundColor(.white)
//                .clipShape(RoundedRectangle(cornerRadius: 15))
//                .padding(.horizontal)
//        }
//    }
//}

struct UnauthenticatedView: View {
    var body: some View {
        VStack {
            Text("Please log in to access the settings.")
                .font(.headline)
                .foregroundColor(.red)
        }
    }
}
