import Foundation
import SwiftUI


struct RegisterForm: View {
    @State private var email = ""
    @State private var password = ""
    @State private var confirmPassword = ""
    @State private var isSecure = true
    @State private var isConfirmSecure = true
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
            
            // Confirm password field
            CustomSecureField(
                title: "Confirm Password",
                text: $confirmPassword,
                isSecure: $isConfirmSecure
            )
            
            // Terms and conditions
            HStack(spacing: 8) {
                Text("By signing up, you agree to our")
                    .font(.custom("SF Pro Text", size: 12))
                    .foregroundColor(AppColors.textColor.opacity(0.6))
                
                Button("Terms & Privacy Policy") {
                    openURL(AppConfig.privacyPolicyURL.absoluteString)
                }
                .font(.custom("SF Pro Text", size: 12))
                .foregroundColor(AppColors.primaryColor)
            }
            .padding(.horizontal, 40)
            
            // Register button
            Button(action: registerUser) {
                HStack {
                    if authManager.isLoading {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle())
                            .scaleEffect(0.8)
                    } else {
                        Text("Create Account")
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
                .disabled(authManager.isLoading || !isFormValid)
                .opacity((authManager.isLoading || !isFormValid) ? 0.6 : 1.0)
            }
            .padding(.horizontal, 40)
            .padding(.top, 10)
        }
        .alert("Registration Error", isPresented: $showAlert) {
            Button("OK") { }
        } message: {
            Text(errorMessage)
        }
    }
    
    func openURL(_ urlString: String) {
        if let url = URL(string: urlString), UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
    }
    
    private var isFormValid: Bool {
        !email.isEmpty && !password.isEmpty && password == confirmPassword && password.count >= 6
    }
    
    private func registerUser() {
        guard password == confirmPassword else {
            errorMessage = "Passwords do not match"
            showAlert = true
            return
        }
        
        guard password.count >= 6 else {
            errorMessage = "Password must be at least 6 characters"
            showAlert = true
            return
        }
        
        Task {
            do {
                try await authManager.signUpWithEmail(email: email, password: password)
            } catch {
                let errorMessageString = (error as? LocalizedError)?.errorDescription ?? "An unknown error occurred."
                
                await MainActor.run {
                    errorMessage = errorMessageString
                    showAlert = true
                }
            }
        }
    }
}

struct CustomTextField: View {
    let title: String
    @Binding var text: String
    let icon: String
    var keyboardType: UIKeyboardType = .default
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.custom("SF Pro Text", size: 14).weight(.medium))
                .foregroundColor(AppColors.textColor)
            
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 16))
                    .foregroundColor(AppColors.textColor.opacity(0.6))
                    .frame(width: 20)
                
                TextField("Enter \(title.lowercased())", text: $text)
                    .font(.custom("SF Pro Text", size: 16))
                    .keyboardType(keyboardType)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(AppColors.cardBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(AppColors.lightGray, lineWidth: 1)
            )
            .cornerRadius(12)
        }
        .padding(.horizontal, 40)
    }
}

struct CustomSecureField: View {
    let title: String
    @Binding var text: String
    @Binding var isSecure: Bool
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.custom("SF Pro Text", size: 14).weight(.medium))
                .foregroundColor(AppColors.textColor)
            
            HStack(spacing: 12) {
                Image(systemName: "lock")
                    .font(.system(size: 16))
                    .foregroundColor(AppColors.textColor.opacity(0.6))
                    .frame(width: 20)
                
                if isSecure {
                    SecureField("Enter \(title.lowercased())", text: $text)
                        .font(.custom("SF Pro Text", size: 16))
                } else {
                    TextField("Enter \(title.lowercased())", text: $text)
                        .font(.custom("SF Pro Text", size: 16))
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                }
                
                Button(action: { isSecure.toggle() }) {
                    Image(systemName: isSecure ? "eye.slash" : "eye")
                        .font(.system(size: 16))
                        .foregroundColor(AppColors.textColor.opacity(0.6))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(AppColors.cardBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(AppColors.lightGray, lineWidth: 1)
            )
            .cornerRadius(12)
        }
        .padding(.horizontal, 40)
    }
}
