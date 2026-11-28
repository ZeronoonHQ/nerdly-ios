//
//  Login.swift
//  Nerdly
//
//  Created by Fort on 16/05/2025.
//


import Foundation
import SwiftUI

struct LoginForm: View {
    @State private var email = ""
    @State private var password = ""
    @State private var isSecure = true
    @State private var errorMessage = ""
    @State private var showAlert = false
    @EnvironmentObject var authManager: AuthManager
    
    var body: some View {
        VStack(spacing: 16) {
            // Email field
            CustomTextField(
                title: "Email",
                text: $email,
                icon: "envelope",
                keyboardType: .emailAddress
            )
            
            // Password field
            CustomSecureField(
                title: "Password",
                text: $password,
                isSecure: $isSecure
            )
            
            // Forgot password
//            HStack {
//                Spacer()
//                Button("Forgot Password?") {
//                    // Handle forgot password
//                }
//                .font(.custom("SF Pro Text", size: 14))
//                .foregroundColor(AppColors.primaryColor)
//            }
//            .padding(.horizontal, 40)
            
            // Login button
            Button(action: loginUser) {
                HStack {
                    if authManager.isLoading {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle())
                            .scaleEffect(0.8)
                    } else {
                        Text("Sign In")
                            .font(.custom("SF Pro Text", size: 16).weight(.semibold))
                    }
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(
                    LinearGradient(
                        colors: [AppColors.primaryColor, AppColors.primaryColor.opacity(0.8)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .cornerRadius(12)
                .disabled(authManager.isLoading || email.isEmpty || password.isEmpty)
                .opacity((authManager.isLoading || email.isEmpty || password.isEmpty) ? 0.6 : 1.0)
            }
            .padding(.horizontal, 40)
            .padding(.top, 10)
        }
        .alert("Login Error", isPresented: $showAlert) {
            Button("OK") { }
        } message: {
            Text(errorMessage)
        }
    }
    
    private func loginUser() {
        Task {
            do {
                try await authManager.signInWithEmail(email: email, password: password)
            } catch {
                let errorMessageString = (error as? LocalizedError)?.errorDescription ?? "Invalid email or password."
                
                await MainActor.run {
                    errorMessage = errorMessageString
                    showAlert = true
                }
            }
        }
    }
}
