//
//  EditProfile.swift
//  Nerdly
//
//  Created by Fort on 19/05/2025.
//

import Foundation
import SwiftUI
import Supabase
import PhotosUI

struct EditProfile: View {
    @Environment(\.presentationMode) var presentationMode
    @EnvironmentObject var nav: AppNavigationManager
    @EnvironmentObject var authManager: AuthManager
    @State private var isDeleting = false
    @State private var deleteError: String?
    @State private var showEditSheet = false
    @State private var selectedField: String = ""
    @State private var selectedValue: String = ""
    @State private var isSaving = false
    @State private var profile: Profile? = Home.globalProfiles.first
    @State private var showDeleteConfirmation = false
    @State private var deleteConfirmationText = ""
    @State private var selectedItem: PhotosPickerItem?
    @State private var selectedImage: UIImage?
    @State private var isUploading = false
    @EnvironmentObject var navigationManager: AppNavigationManager
    let placeholderImage = "https://img.freepik.com/free-vector/user-circles-set_78370-4704.jpg?t=st=1741084577~exp=1741088177~hmac=90ed573824b32da7f803e5f8fabf1055d3432006f574f0943852f87102eef354&w=1480"
    
    var body: some View {
        ZStack {
            // Background gradient
            LinearGradient(
                gradient: Gradient(colors: [AppColors.thirdColor, AppColors.lightGray]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            
            ScrollView {
                VStack(spacing: 24) {
                    // Header
                    HStack {
                        backButton
                        Spacer()
                        Text("Edit Profile")
                            .font(.custom("BreeSerif-Regular", size: 20))
                            .foregroundStyle(AppColors.primaryColor)
                            .fontWeight(.medium)
                        Spacer()
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 10)
                    
                    if let profile = profile {
                        // Profile Image Section
                        VStack(spacing: 16) {
                            AsyncImage(url: URL(string: profile.avatarUrl ?? "")) { image in
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                            } placeholder: {
                                Image(systemName: "person.fill")
                                    .font(.system(size: 40))
                                    .foregroundStyle(AppColors.primaryColor.opacity(0.6))
                            }
                            .frame(width: 100, height: 100)
                            .clipShape(Circle())
                            .overlay(
                                Circle()
                                    .stroke(AppColors.primaryColor.opacity(0.2), lineWidth: 3)
                            )
                            .shadow(color: AppColors.primaryColor.opacity(0.2), radius: 8, x: 0, y: 4)
                            
                            HStack(spacing: 12) {
                                PhotosPicker(selection: $selectedItem, matching: .images, photoLibrary: .shared()) {
                                    ProfileActionButton(title: "Edit Photo", color: AppColors.tagBackground(AppColors.primaryColor), textColor: AppColors.primaryColor)
                                }
                                .onChange(of: selectedItem) { _ in
                                    loadImage()
                                }
                                
                                Button(action: removeDisplayImage) {
                                    ProfileActionButton(title: "Remove", color: AppColors.tagBackground(AppColors.secondaryColor), textColor: Color.red)
                                }
                            }
                        }
                        .padding(.vertical, 20)
                        
                        // Personal Details Card
                        VStack(alignment: .leading, spacing: 0) {
                            SectionHeader(title: "PERSONAL DETAILS")
                                .padding(.horizontal, 20)
                                .padding(.top, 20)
                                .padding(.bottom, 16)
                            
                            VStack(spacing: 0) {
                                ProfileDetailRow(
                                    title: "Display Name",
                                    value: profile.displayName ?? "",
                                    onEdit: {
                                        showEditSheet = true
                                        selectedField = "display_name"
                                        selectedValue = profile.displayName ?? ""
                                    }
                                )
                                
                                Divider()
                                    .background(AppColors.lightGray)
                                    .padding(.horizontal, 20)
                                
                                ProfileDetailRow(
                                    title: "Password",
                                    value: "••••••••",
                                    onEdit: {
                                        showEditSheet = true
                                        selectedField = "password"
                                        selectedValue = ""
                                    }
                                )
                            }
                            .padding(.bottom, 20)
                        }
                        .background(AppColors.cardBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .shadow(color: AppColors.primaryColor.opacity(0.1), radius: 8, x: 0, y: 2)
                        .padding(.horizontal, 24)
                        
                        // Other Section Card
                        VStack(alignment: .leading, spacing: 0) {
                            SectionHeader(title: "OTHER")
                                .padding(.horizontal, 20)
                                .padding(.top, 20)
                                .padding(.bottom, 16)
                            
                            Button(action: {
                                // in-app deletion (App Review 5.1.1(v)); it used to open a web page
                                deleteConfirmationText = ""
                                deleteError = nil
                                showDeleteConfirmation = true
                            }) {
                                HStack(spacing: 16) {
                                    Image(systemName: "trash")
                                        .font(.system(size: 18, weight: .medium))
                                        .foregroundStyle(Color.red)
                                        .frame(width: 40, height: 40)
                                        .background(Color.red.opacity(0.1))
                                        .clipShape(Circle())
                                    
                                    Text("Delete Account")
                                        .font(.custom("BreeSerif-Regular", size: 16))
                                        .foregroundStyle(Color.red)
                                        .fontWeight(.medium)
                                    
                                    Spacer()
                                    
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundStyle(Color.red.opacity(0.6))
                                }
                                .padding(.horizontal, 20)
                                .padding(.vertical, 16)
                            }
                            .padding(.bottom, 20)
                        }
                        .background(AppColors.cardBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .shadow(color: AppColors.primaryColor.opacity(0.1), radius: 8, x: 0, y: 2)
                        .padding(.horizontal, 24)
                        
                    } else {
                        VStack(spacing: 16) {
                            ProgressView()
                                .tint(AppColors.primaryColor)
                            Text("Loading Profile...")
                                .font(.custom("BreeSerif-Regular", size: 16))
                                .foregroundStyle(AppColors.textColor.opacity(0.7))
                        }
                        .padding(.top, 60)
                    }
                }
            }
            
            // Delete Confirmation Modal
            if showDeleteConfirmation {
                Color.black.opacity(0.4)
                    .ignoresSafeArea()
                    .onTapGesture { showDeleteConfirmation = false }
                
                deleteConfirmationModal
                    .transition(.scale.combined(with: .opacity))
                    .animation(.spring(response: 0.6, dampingFraction: 0.8), value: showDeleteConfirmation)
            }
        }
        .sheet(isPresented: $showEditSheet) {
            EditSheet(field: selectedField, value: $selectedValue, isSaving: $isSaving) { newValue in
                updateProfile(field: selectedField, value: newValue)
            }
            .presentationDragIndicator(.visible)
            .presentationDetents([.fraction(0.5), .fraction(0.7)])
            .presentationCornerRadius(20)
        }
        .navigationBarBackButtonHidden(true)
    }
    
    func openURL(_ urlString: String) {
        if let url = URL(string: urlString), UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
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
    
    // MARK: - Delete Confirmation Modal
    private var deleteConfirmationModal: some View {
        VStack(spacing: 24) {
            // Warning icon
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 48))
                .foregroundStyle(Color.red)
                .padding(.top, 8)
            
            VStack(spacing: 12) {
                Text("Delete Account")
                    .font(.custom("BreeSerif-Regular", size: 20))
                    .foregroundColor(AppColors.textColor)
                    .fontWeight(.semibold)
                
                Text("This action cannot be undone. All your data will be permanently deleted.")
                    .font(.custom("BreeSerif-Regular", size: 14))
                    .foregroundColor(AppColors.textColor.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
            }
            
            if isDeleting {
                ProgressView("Deleting your account...")
            } else if let deleteError {
                Text(deleteError)
                    .font(.system(size: 13))
                    .foregroundColor(.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
            }
            
            TextField("Type DELETE to confirm", text: $deleteConfirmationText)
                .disableAutocorrection(true)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .padding(.horizontal, 20)
            
            HStack(spacing: 12) {
                Button("Cancel") {
                    showDeleteConfirmation = false
                    deleteConfirmationText = ""
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(AppColors.lightGray)
                .foregroundStyle(AppColors.textColor)
                .font(.custom("BreeSerif-Regular", size: 16))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                
                Button("Delete") {
                    if deleteConfirmationText == "DELETE" {
                        deleteAccount()
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(deleteConfirmationText == "DELETE" && !isDeleting ? Color.red : Color.red.opacity(0.5))
                .foregroundStyle(.white)
                .font(.custom("BreeSerif-Regular", size: 16))
                .fontWeight(.medium)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .disabled(deleteConfirmationText != "DELETE" || isDeleting)
            }
            .padding(.horizontal, 20)
        }
        .frame(width: 340)
        .padding(.vertical, 32)
        .background(AppColors.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .shadow(color: Color.black.opacity(0.15), radius: 20, x: 0, y: 10)
    }
    
    // MARK: - Update Profile Functions
    private func changeDisplayImage() {
        let newImageUrl = "https://example.com/new-profile-image.jpg"
        updateProfile(field: "avatar_url", value: newImageUrl)
    }
    
    private func removeDisplayImage() {
        updateProfile(field: "avatar_url", value: placeholderImage)
    }
    
    private func deleteAccount() {
        guard !isDeleting else { return }
        isDeleting = true
        deleteError = nil

        Task {
            do {
                // apps-api deletes every Nerdly row of this user and the account itself
                _ = try await AppsAPI.postJSON("nerdly/delete-account", [:], timeout: 60)
                await authManager.signOut()
                await MainActor.run {
                    isDeleting = false
                    showDeleteConfirmation = false
                    Home.globalProfiles = []
                    nav.reset()
                }
            } catch {
                await MainActor.run {
                    isDeleting = false
                    deleteError = error.localizedDescription
                }
            }
        }
    }
    
    private func updateProfile(field: String, value: String) {
        guard let userID = supabase.auth.currentUser?.id else { return }
        isSaving = true
        
        Task {
            do {
                if field == "password" { updatePassword(newPassword: value) }
                if field == "email" { updateEmail(newEmail: value) }
                if field == "display_name" || field == "avatar_url" {
                    try await supabase
                        .from("profiles")
                        .update([field: value])
                        .eq("id", value: userID)
                        .single()
                        .execute()
                    
                    try await supabase
                        .from("profiles")
                        .update(["updated_at": Date()])
                        .eq("id", value: userID)
                        .single()
                        .execute()
                }
                
                DispatchQueue.main.async {
                    if field == "display_name" { profile?.displayName = value }
                    if field == "avatar_url" { profile?.avatarUrl = value }
                    isSaving = false
                    showEditSheet = false
                }
            } catch {
                print("Update failed:", error)
                isSaving = false
            }
        }
    }
    
    private func updatePassword(newPassword: String) {
        guard let userID = profile?.id else { return }
        isSaving = true
        
        Task {
            do {
                try await supabase.auth.update(user: UserAttributes(password: newPassword))
                
                DispatchQueue.main.async {
                    isSaving = false
                    showEditSheet = false
                }
            } catch {
                print("Update failed:", error)
                isSaving = false
            }
        }
    }
    
    private func loadImage() {
        Task {
            if let data = try? await selectedItem?.loadTransferable(type: Data.self),
               let uiImage = UIImage(data: data) {
                selectedImage = uiImage
                uploadImageToSupabase(image: uiImage)
            }
        }
    }
    
    private func uploadImageToSupabase(image: UIImage) {
        guard let imageData = image.jpegData(compressionQuality: 0.8) else { return }
        
        let fileName = "profile_images/\(UUID().uuidString).jpg"
        isUploading = true
        
        Task {
            do {
                let bucket = "profile-images"
                let response = try await supabase.storage.from(bucket).upload(
                    path: fileName,
                    file: imageData,
                    options: FileOptions(contentType: "image/jpeg")
                )
                
                let publicURL = try supabase.storage.from(bucket).getPublicURL(path: fileName)
                updateProfile(field: "avatar_url", value: publicURL.absoluteString)

            } catch {
                print("Upload failed:", error)
            }
            
            isUploading = false
        }
    }
    
    private func updateEmail(newEmail: String) {
        guard let userID = supabase.auth.currentUser?.id else { return }
        isSaving = true
        
        Task {
            do {
                try await supabase.auth.update(user: UserAttributes(email: newEmail))
                
                DispatchQueue.main.async {
                    isSaving = false
                    showEditSheet = false
                }
            } catch {
                print("Update failed:", error)
                isSaving = false
            }
        }
    }
}

// MARK: - Supporting Views

struct SectionHeader: View {
    let title: String
    
    var body: some View {
        Text(title)
            .font(.custom("BreeSerif-Regular", size: 14))
            .foregroundStyle(AppColors.primaryColor)
            .fontWeight(.medium)
            .textCase(.uppercase)
            .tracking(0.5)
    }
}

struct EditSheet: View {
    let field: String
    @Binding var value: String
    @Binding var isSaving: Bool
    var onSave: (String) -> Void
    @Environment(\.presentationMode) var presentationMode
    
    var body: some View {
        NavigationView {
            ZStack {
                AppColors.thirdColor.ignoresSafeArea()
                
                VStack(spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Edit \(field.capitalized)")
                            .font(.custom("BreeSerif-Regular", size: 16))
                            .foregroundStyle(AppColors.textColor.opacity(0.7))
                        
                        TextField("Enter new \(field)", text: $value)
                            .disableAutocorrection(true)
                            .padding(16)
                            .background(AppColors.cardBackground)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(AppColors.primaryColor.opacity(0.2), lineWidth: 1)
                            )
                    }
                    
                    if isSaving {
                        ProgressView()
                            .tint(AppColors.primaryColor)
                            .scaleEffect(1.2)
                    } else {
                        Button("Save Changes") {
                            onSave(value)
                        }
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(AppColors.primaryColor)
                        .foregroundStyle(.white)
                        .font(.custom("BreeSerif-Regular", size: 16))
                        .fontWeight(.medium)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .shadow(color: AppColors.primaryColor.opacity(0.3), radius: 8, x: 0, y: 4)
                    }
                    
                    Spacer()
                }
                .padding(24)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        presentationMode.wrappedValue.dismiss()
                    }
                    .foregroundColor(AppColors.primaryColor)
                }
            }
        }
    }
}

struct ProfileActionButton: View {
    let title: String
    let color: Color
    var textColor: Color = AppColors.textColor
    
    var body: some View {
        Text(title)
            .font(.custom("BreeSerif-Regular", size: 14))
            .foregroundStyle(textColor)
            .fontWeight(.medium)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(color)
            .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

struct ProfileDetailRow: View {
    let title: String
    let value: String
    var onEdit: () -> Void
    
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .foregroundStyle(AppColors.textColor)
                    .font(.custom("BreeSerif-Regular", size: 16))
                    .fontWeight(.medium)
                
                Text(value)
                    .foregroundStyle(AppColors.textColor.opacity(0.7))
                    .font(.custom("BreeSerif-Regular", size: 14))
            }
            
            Spacer()
            
            Button(action: onEdit) {
                Text("Edit")
                    .font(.custom("BreeSerif-Regular", size: 14))
                    .foregroundStyle(AppColors.primaryColor)
                    .fontWeight(.medium)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(AppColors.tagBackground(AppColors.primaryColor))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }
}
