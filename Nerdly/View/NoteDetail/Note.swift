//
//  Note.swift
//  Nerdly
//
//  Created by Fort on 18/05/2025.
//

import Foundation
import SwiftUI
import Combine
import Supabase

class NoteManager: ObservableObject {
    @Published var notes: [Note] = []
    @Published var selectedNote: Note?
    @Published var selectedDatabaseNote: DatabaseNote?
    
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?
    
    private var cancellables = Set<AnyCancellable>()
    private let supabaseService = SupabaseService.shared
    
    // MARK: - Initialization
    init() {
        loadNotes()
    }
    
    // MARK: - Data Loading
    func loadNotes() {
        isLoading = true
        errorMessage = nil
        
        supabaseService.fetchNotes()
            .receive(on: DispatchQueue.main)
            .sink(
                receiveCompletion: { [weak self] completion in
                    self?.isLoading = false
                    
                    if case .failure(let error) = completion {
                        self?.errorMessage = "Failed to load notes: \(error.localizedDescription)"
                        print("Error loading notes: \(error)")
                    }
                },
                receiveValue: { [weak self] notes in
                    self?.notes = notes
                }
            )
            .store(in: &cancellables)
    }
    
//    func loadNote(id: UUID) {
//        isLoading = true
//        errorMessage = nil
//        
//        supabaseService.fetchNote(id: id)
//            .receive(on: DispatchQueue.main)
//            .sink(
//                receiveCompletion: { [weak self] completion in
//                    self?.isLoading = false
//                    
//                    if case .failure(let error) = completion {
//                        self?.errorMessage = "Failed to load note: \(error.localizedDescription)"
//                        print("Error loading note: \(error)")
//                    }
//                },
//                receiveValue: { [weak self] note in
//                    if let note = note {
//                        self?.selectedNote = note
//                        self?.selectedDatabaseNote = note
//                    } else {
//                        self?.errorMessage = "Note not found"
//                    }
//                }
//            )
//            .store(in: &cancellables)
//    }
    
    // Filter notes by type
    func filterNotes(by type: Note.NoteType) -> [Note] {
        if type == .mixed {
            return notes
        } else {
            return notes.filter { $0.type == type }
        }
    }
    
    // Filter notes by tag
    func filterNotes(byTag tag: String) -> [Note] {
        return notes.filter { $0.tags.contains(tag) }
    }
    
    // Search notes
    func searchNotes(query: String) -> [Note] {
        if query.isEmpty {
            return notes
        } else {
            let lowercasedQuery = query.lowercased()
            return notes.filter {
                $0.title.lowercased().contains(lowercasedQuery) ||
                $0.content.lowercased().contains(lowercasedQuery) ||
                $0.tags.contains { $0.lowercased().contains(lowercasedQuery) }
            }
        }
    }
    
    // For testing only - will be removed in production
    func loadSampleNotes() {
        print("WARNING: Using sample notes instead of database data")
        
        isLoading = true
        
        // Simulate async loading
//        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
        self.notes = [
                Note(
                    title: "Quantum Physics Basics",
                    content: "Quantum physics is the study of matter and energy at its most fundamental level...",
                    date: "May 10, 2025",
                    icon: "atom",
                    tags: ["Physics", "Quantum", "Science"],
                    colorHex: "#4B68DA",
                    type: .text,
                    summary: "An introduction to the fundamental concepts of quantum physics."
                ),
                Note(
                    title: "Machine Learning Algorithms",
                    content: "Machine learning algorithms can be categorized into supervised, unsupervised...",
                    date: "May 5, 2025",
                    icon: "cpu",
                    tags: ["AI", "Machine Learning", "Tech"],
                    colorHex: "#FF9500",
                    type: .text
                ),
                Note(
                    title: "History of Renaissance Art",
                    content: "The Renaissance was a period of great artistic and cultural revival...",
                    date: "April 28, 2025",
                    icon: "paintbrush.pointed.fill",
                    tags: ["Art", "History", "Renaissance"],
                    colorHex: "#AF52DE",
                    type: .text
                ),
                Note(
                    title: "Neuroscience Lecture",
                    content: "Recording of Professor Smith's lecture on neuroplasticity...",
                    date: "April 20, 2025",
                    icon: "waveform",
                    tags: ["Neuroscience", "Biology", "Lecture"],
                    colorHex: "#30D158",
                    type: .audio
                ),
                Note(
                    title: "Organic Chemistry Structures",
                    content: "Visual notes on organic chemistry molecular structures...",
                    date: "April 15, 2025",
                    icon: "camera.fill",
                    tags: ["Chemistry", "Organic", "Molecules"],
                    colorHex: "#FF453A",
                    type: .image
                )
            ]
            
            // Set a sample selected note
        self.selectedNote = self.notes.first
//        self?.selectedDatabaseNote = self?.notes.first
            
        self.isLoading = false
//        }
    }
}


// Updates to existing extension for better Color handling
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
    
    func toHex() -> String {
        let uic = UIColor(self)
        guard let components = uic.cgColor.components, components.count >= 3 else {
            return "#000000"
        }
        let r = Float(components[0])
        let g = Float(components[1])
        let b = Float(components[2])
        return String(format: "#%02lX%02lX%02lX", lroundf(r * 255), lroundf(g * 255), lroundf(b * 255))
    }
}

import SwiftUI
import Supabase

// MARK: - Add to Folder Sheet View
struct AddToFolderSheet: View {
    @Environment(\.presentationMode) var presentationMode
    @EnvironmentObject var noteManager: NoteManager
    @State private var folders: [DatabaseFolder] = []
    @State private var selectedFolder: DatabaseFolder? = nil
    @State private var isLoading = true
    @State private var errorMessage: String? = nil
    @State private var isUpdating = false
    @State private var showSuccessMessage = false
    
    let note: Note
    let onFolderAssigned: (DatabaseFolder?) -> Void
    
    var body: some View {
        NavigationView {
            ZStack {
                AppColors.thirdColor.ignoresSafeArea()
                
                VStack(spacing: 20) {
                    // Note info header
                    noteInfoHeader
                    
                    if isLoading {
                        loadingView
                    } else if let error = errorMessage {
                        errorView(message: error)
                    } else {
                        folderSelectionView
                    }
                    
                    Spacer()
                    
                    // Buttons at bottom
                    buttonSection
                }
                .padding()
                .navigationBarTitleDisplayMode(.inline)
                .navigationBarItems(
                    leading: closeButton,
                    trailing: EmptyView()
                )
                
                // Success overlay
                if showSuccessMessage {
                    successOverlay
                }
            }
            .onAppear {
                fetchFolders()
                checkCurrentFolder()
            }
        }
    }
    
    // MARK: - View Components
    
    private var noteInfoHeader: some View {
        HStack(spacing: 14) {
            // Note icon
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(note.color.opacity(0.15))
                    .frame(width: 50, height: 50)
                
                Image(systemName: note.icon)
                    .font(.system(size: 22))
                    .foregroundColor(note.color)
            }
            
            // Note title and date
            VStack(alignment: .leading, spacing: 4) {
                Text(note.title)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(AppColors.textColor)
                    .lineLimit(1)
                
                Text(note.date)
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
        }
        .padding()
        .background(Color.white)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
    }
    
    private var loadingView: some View {
        VStack {
            ProgressView()
                .scaleEffect(1.2)
                .padding()
            Text("Loading folders...")
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: 300)
        .background(Color.white)
        .cornerRadius(16)
    }
    
    private func errorView(message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 40))
                .foregroundColor(.orange)
            
            Text(message)
                .font(.headline)
                .multilineTextAlignment(.center)
            
            Button("Try Again") {
                fetchFolders()
            }
            .padding()
            .background(AppColors.primaryColor)
            .foregroundColor(.white)
            .cornerRadius(10)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: 300)
        .background(Color.white)
        .cornerRadius(16)
    }
    
    private var folderSelectionView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Select Folder")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(AppColors.textColor)
                .padding(.horizontal)
            
            FolderDropdownContent(
                folders: folders,
                selectedFolder: $selectedFolder,
                onFolderSelected: {}
            )
        }
        .padding(.vertical)
        .background(Color.white)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
    }
    
    private var buttonSection: some View {
        HStack(spacing: 12) {
            // Cancel button
            Button(action: {
                presentationMode.wrappedValue.dismiss()
            }) {
                Text("Cancel")
                    .font(.system(size: 16, weight: .medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color.gray.opacity(0.1))
                    .foregroundColor(.gray)
                    .cornerRadius(12)
            }
            
            // Save button
            Button(action: {
                updateNoteFolder()
            }) {
                if isUpdating {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle())
                        .scaleEffect(0.8)
                } else {
                    Text("Save")
                        .font(.system(size: 16, weight: .medium))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(AppColors.primaryColor)
            .foregroundColor(.white)
            .cornerRadius(12)
            .disabled(isUpdating)
        }
    }
    
    private var closeButton: some View {
        Button(action: {
            presentationMode.wrappedValue.dismiss()
        }) {
            Image(systemName: "xmark")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(AppColors.textColor)
                .padding(8)
                .background(Color.gray.opacity(0.1))
                .clipShape(Circle())
        }
    }
    
    private var successOverlay: some View {
        ZStack {
            Color.black.opacity(0.4)
                .edgesIgnoringSafeArea(.all)
                .onTapGesture {
                    showSuccessMessage = false
                    presentationMode.wrappedValue.dismiss()
                }
            
            VStack(spacing: 18) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 60))
                    .foregroundColor(AppColors.primaryColor)
                
                Text("Note added to folder successfully!")
                    .font(.system(size: 18, weight: .semibold))
                    .multilineTextAlignment(.center)
                
                Button("Done") {
                    showSuccessMessage = false
                    presentationMode.wrappedValue.dismiss()
                }
                .padding(.horizontal, 40)
                .padding(.vertical, 12)
                .background(AppColors.primaryColor)
                .foregroundColor(.white)
                .cornerRadius(12)
            }
            .padding(30)
            .background(Color.white)
            .cornerRadius(20)
            .shadow(color: Color.black.opacity(0.2), radius: 10, x: 0, y: 5)
            .padding(40)
        }
    }
    
    // MARK: - Folder Selection Content
    private struct FolderDropdownContent: View {
        let folders: [DatabaseFolder]
        @Binding var selectedFolder: DatabaseFolder?
        let onFolderSelected: () -> Void
        
        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                // Remove from folder option (default)
                Button(action: {
                    selectedFolder = nil
                    onFolderSelected()
                }) {
                    HStack {
                        Image(systemName: "tray.fill")
                            .foregroundColor(selectedFolder == nil ? AppColors.primaryColor : .gray)
                        
                        Text("No Folder")
                            .font(.system(size: 16, weight: selectedFolder == nil ? .semibold : .regular))
                            .foregroundColor(selectedFolder == nil ? AppColors.primaryColor : AppColors.textColor)
                        
                        Spacer()
                        
                        if selectedFolder == nil {
                            Image(systemName: "checkmark")
                                .foregroundColor(AppColors.primaryColor)
                        }
                    }
                    .padding(.vertical, 12)
                    .padding(.horizontal, 16)
                }
                
                Divider()
                
                // Folders section
                if !folders.isEmpty {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(folders, id: \.id) { folder in
                                Button(action: {
                                    selectedFolder = folder
                                    onFolderSelected()
                                }) {
                                    HStack {
                                        Image(systemName: "folder.fill")
                                            .foregroundColor(selectedFolder?.id == folder.id ? AppColors.primaryColor : .gray)
                                        
                                        Text(folder.name)
                                            .font(.system(size: 16, weight: selectedFolder?.id == folder.id ? .semibold : .regular))
                                            .foregroundColor(selectedFolder?.id == folder.id ? AppColors.primaryColor : AppColors.textColor)
                                        
                                        Spacer()
                                        
                                        if selectedFolder?.id == folder.id {
                                            Image(systemName: "checkmark")
                                                .foregroundColor(AppColors.primaryColor)
                                        }
                                    }
                                    .padding(.vertical, 12)
                                    .padding(.horizontal, 16)
                                }
                                
                                Divider()
                            }
                        }
                    }
                    .frame(maxHeight: 220)
                } else {
                    VStack(alignment: .center, spacing: 8) {
                        Text("No folders yet")
                            .font(.system(size: 15))
                            .foregroundColor(.secondary)
                            .padding(.top, 12)
                            .padding(.bottom, 12)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }
    
    // MARK: - Data Methods
    
    private func fetchFolders() {
        isLoading = true
        errorMessage = nil
        
        Task {
            do {
                let response: [DatabaseFolder] = try await supabase
                    .from("folders")
                    .select()
                    .order("created_at", ascending: false)
                    .execute()
                    .value
                
                await MainActor.run {
                    self.folders = response
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    print("Failed to fetch folders: \(error)")
                    self.errorMessage = "Could not load folders. Please try again."
                    self.isLoading = false
                }
            }
        }
    }
    
    private func checkCurrentFolder() {
        if let folderId = note.folderId {
            Task {
                do {
                    let response: [DatabaseFolder] = try await supabase
                        .from("folders")
                        .select()
                        .eq("id", value: folderId)
                        .execute()
                        .value
                    
                    await MainActor.run {
                        if let folder = response.first {
                            self.selectedFolder = folder
                        }
                    }
                } catch {
                    print("Failed to get current folder: \(error)")
                }
            }
        }
    }
    
    private func updateNoteFolder() {
        isUpdating = true
        
        Task {
            do {
                // Create a properly typed payload for update
                // We need to handle nil values correctly for Encodable conformance
                var payload: [String: UUID?] = [:]
                payload["folder_id"] = selectedFolder?.id
                
                // Update note in database with selected folder ID
                let updatedNote = try await supabase
                    .from("notes")
                    .update(payload)
                    .eq("id", value: note.id)
                    .execute()
                    .value
                
                await MainActor.run {
                    isUpdating = false
                    showSuccessMessage = true
                    onFolderAssigned(selectedFolder)
                    // Also update the note in the manager
                    noteManager.updateSelectedNoteFolder(folderId: selectedFolder?.id)
                }
            } catch {
                await MainActor.run {
                    isUpdating = false
                    errorMessage = "Failed to update note. Please try again."
                    print("Error updating note folder: \(error)")
                }
            }
        }
    }
}

// MARK: - NoteManager Extension
extension NoteManager {
    func updateSelectedNoteFolder(folderId: UUID?) {
        if var note = selectedNote {
            note.folderId = folderId
            selectedNote = note
        }
    }
}
