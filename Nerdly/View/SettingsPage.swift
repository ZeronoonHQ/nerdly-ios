//
//  SettingsPage.swift
//  Nerdly
//
//  Created by Fort on 19/05/2025.
//

import SwiftUI
import RevenueCatUI


struct SettingsPage: View {
    @EnvironmentObject var navigationManager: AppNavigationManager
    @Environment(\.presentationMode) var presentationMode
    @State private var notificationsEnabled = false
    @State private var isCustomerCenterPresented = false
    
    private let menuItems: [(title: String, icon: String, destination: String)] = [
        ("Manage Subscription", "calendar", ""),
        ("Report an Issue", "ladybug", "Plans")
    ]
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Background gradient
                LinearGradient(
                    gradient: Gradient(colors: [AppColors.thirdColor, AppColors.lightGray]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
                
                VStack(alignment: .leading, spacing: 20) {
                    // Header with back button
                    HStack {
                        backButton
                        Spacer()
                    }
                    .padding(.horizontal, 0)
                    .padding(.top, 10)
                    
                    // Settings title
                    Text("SETTINGS")
                        .font(.custom("BreeSerif-Regular", size: 20))
                        .foregroundStyle(AppColors.primaryColor)
                        .fontWeight(.medium)
                        .padding(.bottom, 10)
                    
                    // Menu items in a card
                    VStack(spacing: 0) {
                        ForEach(Array(menuItems.enumerated()), id: \.element.title) { index, item in
                            Button(action: {
                                if item.title == "Report an Issue" {
                                    sendEmail(to: "Info@Zeronoon.com")
                                } else if item.title == "Manage Subscription" {
                                    self.isCustomerCenterPresented = true
                                }
                            }) {
                                menuRow(item: item, width: geometry.size.width, isLast: index == menuItems.count - 1)
                            }
                        }
                    }
                    .background(AppColors.cardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .shadow(color: AppColors.primaryColor.opacity(0.1), radius: 8, x: 0, y: 2)
                    
                    // Push notifications toggle in a card
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Push Notifications")
                                .font(.custom("BreeSerif-Regular", size: 16))
                                .foregroundStyle(AppColors.textColor)
                                .fontWeight(.medium)
                            
                            Text("Stay updated with the latest news")
                                .font(.custom("BreeSerif-Regular", size: 12))
                                .foregroundStyle(AppColors.textColor.opacity(0.7))
                        }
                        
                        Spacer()
                        
                        Toggle(isOn: $notificationsEnabled) {
                            Text("")
                        }
                        .tint(AppColors.primaryColor)
                    }
                    .padding(20)
                    .background(AppColors.cardBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .shadow(color: AppColors.primaryColor.opacity(0.1), radius: 8, x: 0, y: 2)
                    
                    Spacer()
                }
                .padding(.horizontal, 24)
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                EmptyView()
            }
        }
        .sheet(isPresented: $isCustomerCenterPresented) {
            CustomerCenterView()
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(20)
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
    
    private var backButton: some View {
        Button(action: { presentationMode.wrappedValue.dismiss() }) {
            HStack(spacing: 8) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(AppColors.primaryColor)
                
                Text("Back")
                    .font(.custom("BreeSerif-Regular", size: 16))
                    .foregroundColor(AppColors.primaryColor)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(AppColors.tagBackground(AppColors.primaryColor))
            .clipShape(Capsule())
        }
    }
    
    private func menuRow(item: (title: String, icon: String, destination: String), width: CGFloat, isLast: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                // Icon container
                Image(systemName: item.icon)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(AppColors.primaryColor)
                    .frame(width: 40, height: 40)
                    .background(AppColors.tagBackground(AppColors.primaryColor))
                    .clipShape(Circle())
                
                // Title
                Text(item.title)
                    .foregroundStyle(AppColors.textColor)
                    .font(.custom("BreeSerif-Regular", size: 16))
                    .fontWeight(.medium)
                
                Spacer()
                
                // Arrow
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(AppColors.primaryColor.opacity(0.6))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            
            if !isLast {
                Divider()
                    .background(AppColors.lightGray)
                    .padding(.leading, 76) // Align with text
            }
        }
    }
}

#Preview {
    SettingsPage()
}
