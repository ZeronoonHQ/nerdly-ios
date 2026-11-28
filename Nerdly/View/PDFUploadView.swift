//
//  PDFUploadView.swift
//  Nerdly
//
//  Created by Fort on 21/05/2025.
//

import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct PDFUploadView: View {
    let noteService: NoteService
    let onCancel: () -> Void
    let onSave: () -> Void
    
    @State private var isShowingDocumentPicker = false
    @State private var selectedPDFURL: URL?
    @State private var isUploading = false
    @State private var uploadProgress: Double = 0.0
    @State private var errorMessage: String?
    @State private var successMessage: String?
    @State private var extractedText: String = ""
    @State private var showingProcessingView = false
    
    let userId = supabase.auth.currentUser?.id
    
    var body: some View {
        NavigationStack {
            ZStack {
                AppColors.thirdColor.ignoresSafeArea()
                
                VStack(spacing: 24) {
                    // Header
                    HStack {
                        Button("Cancel") {
                            onCancel()
                        }
                        .foregroundColor(AppColors.primaryColor)
                        
                        Spacer()
                        
                        Text("PDF Document")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(AppColors.textColor)
                        
                        Spacer()
                        
                        Button("Done") {
                            onSave()
                        }
                        .foregroundColor(AppColors.primaryColor)
                        .disabled(extractedText.isEmpty)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    
                    ScrollView {
                        VStack(spacing: 24) {
                            // Upload Section
                            VStack(spacing: 16) {
                                // Upload Button
                                Button(action: {
                                    isShowingDocumentPicker = true
                                }) {
                                    VStack(spacing: 12) {
                                        ZStack {
                                            Circle()
                                                .fill(AppColors.secondaryColor.opacity(0.15))
                                                .frame(width: 80, height: 80)
                                            
                                            Image(systemName: selectedPDFURL == nil ? "doc.fill.badge.plus" : "doc.fill")
                                                .font(.system(size: 32))
                                                .foregroundColor(AppColors.secondaryColor)
                                        }
                                        
                                        VStack(spacing: 4) {
                                            Text(selectedPDFURL == nil ? "Select PDF Document" : "Change PDF Document")
                                                .font(.system(size: 16, weight: .semibold))
                                                .foregroundColor(AppColors.textColor)
                                            
                                            Text("Choose a PDF file from your device")
                                                .font(.system(size: 14))
                                                .foregroundColor(.secondary)
                                        }
                                    }
                                    .padding(24)
                                    .frame(maxWidth: .infinity)
                                    .background(Color.white)
                                    .cornerRadius(16)
                                    .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
                                }
                                .buttonStyle(PlainButtonStyle())
                                .disabled(isUploading)
                                
                                // Selected File Info
                                if let pdfURL = selectedPDFURL {
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack {
                                            Image(systemName: "doc.fill")
                                                .foregroundColor(AppColors.secondaryColor)
                                            
                                            Text(pdfURL.lastPathComponent)
                                                .font(.system(size: 14, weight: .medium))
                                                .foregroundColor(AppColors.textColor)
                                                .lineLimit(1)
                                            
                                            Spacer()
                                            
                                            if !isUploading {
                                                Button(action: {
                                                    uploadPDF()
                                                }) {
                                                    Text("Start Process")
                                                        .font(.system(size: 12, weight: .semibold))
                                                        .foregroundColor(.white)
                                                        .padding(.horizontal, 12)
                                                        .padding(.vertical, 6)
                                                        .background(AppColors.primaryColor)
                                                        .cornerRadius(6)
                                                }
                                            }
                                        }
                                        
                                        if isUploading {
                                            VStack(spacing: 8) {
                                                ProgressView(value: uploadProgress)
                                                    .progressViewStyle(LinearProgressViewStyle(tint: AppColors.primaryColor))
                                                
                                                Text("Extracting text from PDF...")
                                                    .font(.system(size: 12))
                                                    .foregroundColor(.secondary)
                                            }
                                        }
                                    }
                                    .padding(16)
                                    .background(AppColors.primaryColor.opacity(0.05))
                                    .cornerRadius(12)
                                }
                            }
                            
                            // Error Message
                            if let error = errorMessage {
                                HStack {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundColor(.red)
                                    
                                    Text(error)
                                        .font(.system(size: 14))
                                        .foregroundColor(.red)
                                    
                                    Spacer()
                                }
                                .padding(12)
                                .background(Color.red.opacity(0.1))
                                .cornerRadius(8)
                            }
                            
                            // Success Message
                            if let success = successMessage {
                                HStack {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(.green)
                                    
                                    Text(success)
                                        .font(.system(size: 14))
                                        .foregroundColor(.green)
                                    
                                    Spacer()
                                }
                                .padding(12)
                                .background(Color.green.opacity(0.1))
                                .cornerRadius(8)
                            }
                            
                            // Extracted Text Preview
//                            if !extractedText.isEmpty {
//                                VStack(alignment: .leading, spacing: 12) {
//                                    Text("Extracted Text Preview")
//                                        .font(.system(size: 16, weight: .semibold))
//                                        .foregroundColor(AppColors.textColor)
//                                    
//                                    ScrollView {
//                                        Text(extractedText.prefix(500) + (extractedText.count > 500 ? "..." : ""))
//                                            .font(.system(size: 14))
//                                            .foregroundColor(AppColors.textColor)
//                                            .frame(maxWidth: .infinity, alignment: .leading)
//                                            .padding(12)
//                                            .background(Color.white)
//                                            .cornerRadius(8)
//                                    }
//                                    .frame(maxHeight: 200)
//                                    
//                                    Text("\(extractedText.count) characters extracted")
//                                        .font(.system(size: 12))
//                                        .foregroundColor(.secondary)
//                                }
//                                .padding(16)
//                                .background(AppColors.secondaryColor.opacity(0.05))
//                                .cornerRadius(12)
//                            }
                        }.fullScreenCover(isPresented: $showingProcessingView) {
                            if !extractedText.isEmpty {
                                NoteProcessingView(
                                    request: createProcessingRequest(with: extractedText),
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
                        .padding(.horizontal, 20)
                    }
                    
                    Spacer()
                }
            }
        }
        .fileImporter(
            isPresented: $isShowingDocumentPicker,
            allowedContentTypes: [UTType.pdf],
            allowsMultipleSelection: false
        ) { result in
            handleFileSelection(result)
        }
    }
    
    private func handleFileSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            if let url = urls.first {
                selectedPDFURL = url
                errorMessage = nil
                successMessage = nil
                extractedText = ""
            }
        case .failure(let error):
            errorMessage = "Failed to select file: \(error.localizedDescription)"
        }
    }
    
    private func uploadPDF() {
        guard let pdfURL = selectedPDFURL else { return }
        
        isUploading = true
        uploadProgress = 0.0
        errorMessage = nil
        successMessage = nil
        
        // Simulate progress updates
        Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { timer in
            if uploadProgress < 0.9 {
                uploadProgress += 0.1
            } else {
                timer.invalidate()
            }
        }
        
        // Start accessing the security scoped resource
        guard pdfURL.startAccessingSecurityScopedResource() else {
            isUploading = false
            errorMessage = "Failed to access the selected PDF file"
            return
        }
        
        defer {
            pdfURL.stopAccessingSecurityScopedResource()
        }
        
        let pdfData: Data
        do {
            pdfData = try Data(contentsOf: pdfURL)
        } catch {
            isUploading = false
            errorMessage = "Failed to read PDF file: \(error.localizedDescription)"
            return
        }
        let fileName = pdfURL.lastPathComponent

        // apps-api /nerdly/pdf-extract: the PDF's text (scanned pages are read by the AI)
        Task {
            do {
                let data = try await AppsAPI.upload("nerdly/pdf-extract", field: "pdf", filename: fileName, mimeType: "application/pdf", data: pdfData)
                let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
                let text = json?["text"] as? String ?? ""
                await MainActor.run {
                    isUploading = false
                    uploadProgress = 1.0
                    if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        errorMessage = "No text found in this PDF."
                    } else {
                        extractedText = text
                        successMessage = "First stage successful!"
                        showingProcessingView = true
                        print("PDF extracted: \(fileName), \(text.count) characters")
                    }
                }
            } catch {
                await MainActor.run {
                    isUploading = false
                    errorMessage = "Extraction failed: \(error.localizedDescription)"
                }
            }
        }
    }
    
    private func createProcessingRequest(with response: String) -> NoteProcessingRequest {
//        let tagArray = tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        
        return NoteProcessingRequest(
            title: "My PDF Note",
            originalContent: extractedText,
            noteType: .pdf,
//            tags: tagArray,
            iconName: "document.viewfinder.fill",
            colorHex: "#007AFF"
//            sourceUrl: youtubeURL
//            transcriptData: response
//            folderId: folderId
        )
    }
}
