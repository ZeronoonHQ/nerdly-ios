//
//  YouTubeVideoView.swift
//  Nerdly
//
//  Created by Fort on 21/05/2025.
//

import SwiftUI

struct YouTubeVideoView: View {
    let noteService: NoteService
    let onCancel: () -> Void
    let onSave: () -> Void
    
    @State private var youtubeURL = ""
    @State private var isProcessing = false
    @State private var errorMessage = ""
    @State private var showingError = false
    @State private var noteTitle = ""
    @State private var processingStatus = "Ready to process..."
    
    @State private var showingProcessingView = false
    
    // Change these to @State properties
    @State private var transcript: String = ""
    @State private var finalTitle: String = ""
    
    let userId = supabase.auth.currentUser?.id
    
    var body: some View {
        NavigationStack {
            ZStack {
                AppColors.thirdColor.ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 24) {
                        // Header
                        headerView
                        
                        // URL Input Section
                        urlInputSection
                        
                        // Processing Status
                        if isProcessing {
                            processingStatusView
                        }
                        
                        // Process Button
                        processButton
                        
                        Spacer(minLength: 40)
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 20)
                }
            }
        }
        .alert("Error", isPresented: $showingError) {
            Button("OK") { }
        } message: {
            Text(errorMessage)
        }
        .fullScreenCover(isPresented: $showingProcessingView) {
            if !transcript.isEmpty {
                NoteProcessingView(
                    request: createProcessingRequest(with: transcript),
                    userId: userId!,
                    onComplete: { @MainActor noteId in
                        showingProcessingView = false
                        onSave()
                    },
                    onCancel: { @MainActor in
                        showingProcessingView = false
                    }
                )
            }
        }
    }
    
    private var headerView: some View {
        VStack(spacing: 8) {
            HStack {
                Button(action: onCancel) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(AppColors.primaryColor)
                }
                
                Spacer()
                
                Text("YouTube Video")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(AppColors.textColor)
                
                Spacer()
                
                Button(action: onCancel) {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(AppColors.primaryColor)
                }
            }
            
            Text("Turn YouTube videos into structured notes")
                .font(.system(size: 14))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
    }
    
    private var urlInputSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("YouTube URL")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(AppColors.textColor)
                
                TextField("Paste YouTube video URL here...", text: $youtubeURL)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .font(.system(size: 15))
                    .autocapitalization(.none)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
            }
            
            VStack(alignment: .leading, spacing: 8) {
                Text("Note Title (Optional)")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(AppColors.textColor)
                
                TextField("Enter a title for your note...", text: $noteTitle)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .font(.system(size: 15))
            }
            
            // URL format help
            VStack(alignment: .leading, spacing: 4) {
                Text("Supported formats:")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(AppColors.textColor)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("• https://www.youtube.com/watch?v=...")
                    Text("• https://youtu.be/...")
                    Text("• https://m.youtube.com/watch?v=...")
                }
                .font(.system(size: 12))
                .foregroundColor(.secondary)
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(AppColors.primaryColor.opacity(0.05))
            .cornerRadius(8)
        }
    }
    
    private var processingStatusView: some View {
        VStack(spacing: 12) {
            ProgressView()
                .scaleEffect(1.2)
                .tint(AppColors.primaryColor)
            
            Text(processingStatus)
                .font(.system(size: 14))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 20)
        .padding(.horizontal, 16)
        .background(Color.white)
        .cornerRadius(12)
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
    }
    
    private var processButton: some View {
        Button(action: processYouTubeVideo) {
            HStack {
                if !isProcessing {
                    Image(systemName: "play.rectangle.fill")
                        .font(.system(size: 16))
                }
                
                Text(isProcessing ? "Processing..." : "Create Note from Video")
                    .font(.system(size: 16, weight: .semibold))
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                (youtubeURL.isEmpty || isProcessing) ?
                AppColors.primaryColor.opacity(0.6) :
                AppColors.primaryColor
            )
            .cornerRadius(12)
        }
        .disabled(youtubeURL.isEmpty || isProcessing)
    }
    
    // Remove 'mutating' keyword
    private func processYouTubeVideo() {
        guard !youtubeURL.isEmpty else { return }
        
        isProcessing = true
        processingStatus = "Fetching video information..."
        errorMessage = ""
        showingError = false
        
        Task {
            do {
                await MainActor.run {
                    processingStatus = "Extracting transcript..."
                }
                
                let extractedTranscript = try await extractYouTubeTranscript(url: youtubeURL)
                
                await MainActor.run {
                    transcript = extractedTranscript
                    processingStatus = "Creating structured notes..."
                    finalTitle = noteTitle.isEmpty ? "YouTube Video Notes" : noteTitle
                }
                
                try await saveYouTubeNote()
                
                await MainActor.run {
                    isProcessing = false
                    showingProcessingView = true
                }
                
            } catch {
                await MainActor.run {
                    isProcessing = false
                    errorMessage = error.localizedDescription
                    showingError = true
                    processingStatus = "Ready to process..."
                }
            }
        }
    }
    
    private func extractYouTubeTranscript(url: String) async throws -> String {
        // apps-api /nerdly/youtube-transcript: the video's captions (errors come back as readable messages)
        let data = try await AppsAPI.postJSON("nerdly/youtube-transcript", ["url": url], timeout: 150)
        guard let jsonResponse = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let transcript = jsonResponse["transcript"] as? String else {
            throw YouTubeError.invalidResponse
        }
        return transcript
    }
    
    
    private func createProcessingRequest(with response: String) -> NoteProcessingRequest {
//        let tagArray = tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        
        return NoteProcessingRequest(
            title: finalTitle,
            originalContent: transcript,
            noteType: .video,
//            tags: tagArray,
            iconName: "play.rectangle",
            colorHex: "#007AFF",
            sourceUrl: youtubeURL
//            transcriptData: response
//            folderId: folderId
        )
    }
    
    private func saveYouTubeNote() async throws {
        // Implementation for saving note if needed
        // For now, we'll just show the processing view
    }
}

enum YouTubeError: LocalizedError {
    case invalidURL
    case invalidServerURL
    case invalidResponse
    case serverError(String)
    case networkError
    
    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Please enter a valid YouTube URL"
        case .invalidServerURL:
            return "Server configuration error"
        case .invalidResponse:
            return "Invalid response from server"
        case .serverError(let message):
            return message
        case .networkError:
            return "Network connection error"
        }
    }
}

#Preview {
    YouTubeVideoView(
        noteService: NoteService(),
        onCancel: {},
        onSave: {}
    )
}
