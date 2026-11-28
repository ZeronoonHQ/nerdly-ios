//
// Updated AuthenticationView.swift
// Nerdly
//

import SwiftUI
import AuthenticationServices
import GoogleSignIn
import GoogleSignInSwift

struct AuthenticationView: View {
    @State private var currentTab: AuthTab = .login
    @EnvironmentObject var authManager: AuthManager
    
    enum AuthTab {
        case login, register
    }
    
    var body: some View {
        ZStack {
            // Background gradient
            LinearGradient(
                colors: [AppColors.thirdColor, AppColors.lightGray],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            
            ScrollView {
                VStack(spacing: 0) {
                    // Header with logo
                    VStack(spacing: 20) {
                        Image("logo")
                            .resizable()
                            .cornerRadius(15)
                            .scaledToFit()
                            .frame(width: 80, height: 80)
                        
                        Text("Welcome to Nerdly")
                            .font(.custom("SF Pro Display", size: 32).weight(.bold))
                            .foregroundColor(AppColors.textColor)
                        
                        Text("Transform your learning with AI-powered notes")
                            .font(.custom("SF Pro Text", size: 16))
                            .foregroundColor(AppColors.textColor.opacity(0.7))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 40)
                    }
                    .padding(.top, 60)
                    .padding(.bottom, 40)
                    
                    // Tab selector
                    HStack(spacing: 0) {
                        TabButton(title: "Sign In", isSelected: currentTab == .login) {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                currentTab = .login
                            }
                        }
                        
                        TabButton(title: "Sign Up", isSelected: currentTab == .register) {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                currentTab = .register
                            }
                        }
                    }
                    .padding(.horizontal, 40)
                    .padding(.bottom, 30)
                    
                    // Auth content
                    VStack(spacing: 20) {
                        if currentTab == .login {
                            LoginForm()
                        } else {
                            RegisterForm()
                        }
                        
                        // Divider
                        HStack {
                            Rectangle()
                                .fill(AppColors.textColor.opacity(0.3))
                                .frame(height: 1)
                            
                            Text("or")
                                .font(.custom("SF Pro Text", size: 14))
                                .foregroundColor(AppColors.textColor.opacity(0.6))
                                .padding(.horizontal, 16)
                            
                            Rectangle()
                                .fill(AppColors.textColor.opacity(0.3))
                                .frame(height: 1)
                        }
                        .padding(.horizontal, 40)
                        
                        // Social login buttons
                        VStack(spacing: 12) {
                            // Apple Sign In
                            SignInWithAppleButton(.signIn) { request in
                                request.requestedScopes = [.email, .fullName]
                            } onCompletion: { result in
                                Task {
                                    await authManager.signInWithApple(result)
                                }
                            }
                            .signInWithAppleButtonStyle(.black)
                            .frame(height: 50)
                            .cornerRadius(12)
                            
                            // Google Sign In
                            GoogleSignInButton(action: {
                                Task {
                                    await authManager.signInWithGoogle()
                                }
                            })
                            .frame(height: 50)
                            .cornerRadius(12)
                            
                            // Guest access
                            Button(action: {
                                Task {
                                    await authManager.startGuestSession()
                                }
                            }) {
                                HStack {
                                    Image(systemName: "person.crop.circle")
                                        .font(.system(size: 18))
                                    Text("Continue as Guest")
                                        .font(.custom("SF Pro Text", size: 16).weight(.medium))
                                }
                                .foregroundColor(AppColors.primaryColor)
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background(AppColors.cardBackground)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(AppColors.primaryColor, lineWidth: 1)
                                )
                                .cornerRadius(12)
                            }
                        }
                        .padding(.horizontal, 40)
                    }
                    .padding(.bottom, 40)
                }
            }
        }
        .navigationBarHidden(true)
    }
}


struct TabButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.custom("SF Pro Text", size: 16).weight(.medium))
                .foregroundColor(isSelected ? AppColors.primaryColor : AppColors.textColor.opacity(0.6))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    Rectangle()
                        .fill(isSelected ? AppColors.primaryColor.opacity(0.1) : Color.clear)
                )
                .overlay(
                    Rectangle()
                        .fill(isSelected ? AppColors.primaryColor : Color.clear)
                        .frame(height: 2),
                    alignment: .bottom
                )
        }
    }
}
