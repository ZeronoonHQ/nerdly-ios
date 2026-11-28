
import SwiftUI
import Supabase
import SuperwallKit
import RevenueCat

// MARK: - Colors
struct AppColors {
    static let primaryColor = Color(red: 224/255, green: 78/255, blue: 53/255)
    static let secondaryColor = Color(red: 245/255, green: 185/255, blue: 83/255)
    static let thirdColor = Color(red: 254/255, green: 244/255, blue: 232/255)
    static let textColor = Color.black
    static let cardBackground = Color.white
    static let lightGray = Color(red: 245/255, green: 245/255, blue: 247/255)
    
    static func tagBackground(_ color: Color) -> Color {
        return color.opacity(0.2)
    }
}

private let freeNoteLimit = 0



// MARK: - Note Service
class NoteService: ObservableObject {
    @Published var notes: [Note] = []
    @Published var folders: [DatabaseFolder] = []
    @Published var tags: [DatabaseTag] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    
    private let supabase = SupabaseManager.shared.client
    
    init() {
        fetchNotes()
        fetchFolders()
        fetchTags()
    }
    
    // MARK: - Fetch Notes
    func fetchNotes() {
        isLoading = true
        errorMessage = nil

        Task {
            do {
                

                let user = try await supabase.auth.session.user
                print("User ID: \(user.id.uuidString)")

                let response = try await supabase
                    .from("notes")
                    .select()
                    .eq("user_id", value: user.id.uuidString)
                    .order("created_at", ascending: false)
                    .execute()
                
                print("response.first")
                print(response)
                print(response.data)
                print(response.value)

                let data = response.data
                let decoder = JSONDecoder()
                decoder.keyDecodingStrategy = .useDefaultKeys
                var decodedNotes = try decoder.decode([DatabaseNote].self, from: data)
                
                print(decodedNotes.count)
                print(decodedNotes)
                
                
                // Fetch tags for each note
                for i in 0..<decodedNotes.count {
                    let noteId = decodedNotes[i].id
                    

                    // 1. Get tag IDs from note_tags table
                    let noteTagsResponse: [DatabaseNoteTags] = try await supabase
                        .from("note_tags")
                        .select()
                        .eq("note_id", value: noteId)
                        .execute()
                        .value
                    
                    
                    

                    // 2. For each tag ID, get tag detail from tags table
                    var tags: [DatabaseTag] = []

                    for tag in noteTagsResponse {
                        let tagDetail: [DatabaseTag] = try await supabase
                            .from("tags")
                            .select()
                            .eq("id", value: tag.tag_id)
                            .execute()
                            .value

                        if let first = tagDetail.first {
                            tags.append(first)
                        }
                    }

                    decodedNotes[i].tags = tags.map { $0.name }

                }

                await MainActor.run {
                    self.notes = decodedNotes.map { $0.toAppNote() }
                    print("Notes: \(self.notes)")
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = "Error: \(error.localizedDescription)"
                    self.isLoading = false
                }
            }
        }
    }


    // MARK: - Create Note
    func createNote(title: String, content: String, noteType: Note.NoteType, tags: [String] = [], icon: String = "doc.fill", colorHex: String? = nil) {
        Task {
            do {
                let hex = colorHex ?? AppColors.primaryColor.toHex()
                let user = try await supabase.auth.session.user
                let currentDate = Date()
                let isoFormatter = ISO8601DateFormatter()
                let isoDateString = isoFormatter.string(from: currentDate)
                
                let dateFormatter = DateFormatter()
                dateFormatter.dateStyle = .medium
                let displayDate = dateFormatter.string(from: currentDate)
                
                // Create the note with correct structure matching database schema
                let newNote = DatabaseNote(
                    id: UUID(),
                    title: title,
                    original_text_content: content,
                    created_at: isoDateString,
                    updated_at: isoDateString,
                    user_id: user.id,
                    tags: tags,
                    note_type: noteType.rawValue,
                    icon_name: icon,
                    color_hex: hex,
                    summary: nil,
                    folder_id: nil,
                    main_structured_content: nil,
                    simplified_explanation: nil,
                    source_url: nil,
                    uploaded_file_path: nil,
                    created_at_app: displayDate
                )
                
                // Insert using PostgrestFilter to handle the dictionaries properly
                try await supabase
                    .from("notes")
                    .insert(newNote)
                    .execute()
                
                await MainActor.run {
                    self.fetchNotes()
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = "Failed to create note: \(error.localizedDescription)"
                }
            }
        }
    }
    
    // MARK: - Fetch Folders
    func fetchFolders() {
        Task {
            do {
                let response: [DatabaseFolder] = try await supabase
                    .from("folders")
                    .select()
                    .order("created_at", ascending: false)
                    .execute()
                    .value
                
                await MainActor.run {
                    print("Folders")
                    print(response)
                    self.folders = response
                }
            } catch {
                print("Failed to fetch folders: \(error)")
            }
        }
    }
    
    // MARK: - Fetch Tags
    func fetchTags() {
        Task {
            do {
                let response: [DatabaseTag] = try await supabase
                    .from("tags")
                    .select()
                    .order("name", ascending: true)
                    .execute()
                    .value
                
                await MainActor.run {
                    print("Tags")
                    print(response)
                    self.tags = response
                }
            } catch {
                print("Failed to fetch tags: \(error)")
            }
        }
    }
    
    // MARK: - Delete Note
    func deleteNote(_ note: Note) {
        Task {
            do {
                try await supabase
                    .from("notes")
                    .delete()
                    .eq("id", value: note.id.uuidString)
                    .execute()
                
                await MainActor.run {
                    self.notes.removeAll { $0.id == note.id }
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = "Failed to delete note: \(error.localizedDescription)"
                }
            }
        }
    }
    
    // MARK: - Search Notes
    func searchNotes(query: String) -> [Note] {
        if query.isEmpty {
            return notes
        }
        return notes.filter { note in
            note.title.localizedCaseInsensitiveContains(query) ||
            note.content.localizedCaseInsensitiveContains(query) ||
            note.tags.contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }
    
    // MARK: - Filter Notes by Type
    func filterNotes(by type: Note.NoteType) -> [Note] {
        if type == .mixed {
            return notes
        }
        return notes.filter { $0.type == type }
    }
}

// MARK: - Components
struct TagView: View {
    let tag: String
    let color: Color
    
    var body: some View {
        Text(tag)
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(AppColors.tagBackground(color))
            .foregroundColor(color)
            .cornerRadius(12)
    }
}

struct NoteCard: View {
    let note: Note
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(note.color.opacity(0.15))
                        .frame(width: 40, height: 40)
                    
                    Image(systemName: note.icon)
                        .font(.system(size: 18))
                        .foregroundColor(note.color)
                }
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(note.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    if let summary = note.summary, !summary.isEmpty {
                        Text(summary)
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                            .lineLimit(2)
                    } else {
                        Text(note.content)
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                            .lineLimit(2)
                    }
                }
                .padding(.leading, 8)
            }
            
            HStack {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(note.tags.prefix(3), id: \.self) { tag in
                            TagView(tag: tag, color: note.color)
                                
                        }
                    }
                }
                .frame(height: 28)
                
                Spacer()
                
                Text(note.date)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
        }
        .padding(16)
        .background(AppColors.cardBackground)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
    }
}

// MARK: - Main Views

struct Home: View {
    @StateObject private var noteService = NoteService()
    @State private var searchText = ""
    @State private var selectedCategory: Note.NoteType = .mixed
    @State private var isNoteSheetPresented = false
    @State private var isNerdlySheetPresented = false
    @State private var showingFolders = false
    @State private var selectedFolder: DatabaseFolder? = nil
    
    @State var showSettingsModal = false
    @State private var isPro = false
    
    @State private var currentNotes = 0
    
    @State var profiles: [Profile] = []
    static var globalProfiles: [Profile] = []
    
    @EnvironmentObject var profileStore: ProfileStore
    
    var filteredNotes: [Note] {
        let searchFiltered = noteService.searchNotes(query: searchText)
        let categoryFiltered = searchFiltered.filter { note in
            if selectedCategory == .mixed {
                return true
            }
            // Convert both to lowercase strings for comparison
            return note.type.rawValue.lowercased() == selectedCategory.rawValue.lowercased()
        }
        
        // Add folder filtering
        if let folder = selectedFolder {
            return categoryFiltered.filter { note in
                note.folderId == folder.id
            }
        } else {
            return categoryFiltered
        }
    }
    
    
    var body: some View {
        NavigationStack {
            ZStack {
                AppColors.thirdColor.ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Top navigation bar
                    HStack {
                        Button(action: {
                            showingFolders.toggle()
                        }) {
                            HStack(spacing: 8) {
                                Image(systemName: "folder.fill")
                                    .foregroundColor(AppColors.primaryColor)
                                
                                Text(selectedFolder?.name ?? "My Notes")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(AppColors.textColor)
                                
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 12))
                                    .foregroundColor(AppColors.primaryColor)
                                    .rotationEffect(showingFolders ? .degrees(180) : .degrees(0))
                                    .animation(.easeInOut(duration: 0.2), value: showingFolders)
                            }
                            .padding(.vertical, 8)
                            .padding(.horizontal, 14)
                            .background(AppColors.primaryColor.opacity(0.1))
                            .cornerRadius(20)
                        }
                        
                        Spacer()
                        
                        Button(action: {
                            noteService.fetchNotes()
                        }) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 20))
                                .foregroundColor(AppColors.primaryColor)
                                .padding(8)
                                .background(AppColors.primaryColor.opacity(0.1))
                                .cornerRadius(12)
                        }
                        
                        Button(action: {
                            showSettingsModal.toggle()
                        }) {
                            Image(systemName: "gearshape.fill")
                                .font(.system(size: 20))
                                .foregroundColor(AppColors.primaryColor)
                                .padding(8)
                                .background(AppColors.primaryColor.opacity(0.1))
                                .cornerRadius(12)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 15)
                    .sheet(isPresented: $showSettingsModal) {
                        SettingsContent(showSettingsModal: $showSettingsModal)
                            .presentationDragIndicator(.visible)
                            .presentationDetents([.fraction(0.9), .large])
                            .presentationCornerRadius(50)
                    }
                    
                    // Folder dropdown
                    if showingFolders {
                        FolderDropdownView(
                            folders: noteService.folders,
                            selectedFolder: $selectedFolder,
                            onFolderSelected: {
                                // Close the dropdown when a folder is selected
                                showingFolders = false
                            }
                        )
                        .padding(.horizontal, 20)
                        .padding(.bottom, 15)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                    
                    // Search bar
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.gray)
                            .padding(.leading, 15)
                        
                        TextField("Search your notes...", text: $searchText)
                            .padding(.vertical, 12)
                    }
                    .background(AppColors.lightGray)
                    .cornerRadius(15)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 15)
                    
                    // Category tabs
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(Note.NoteType.allCases, id: \.self) { category in
                                Button(action: {
                                    selectedCategory = category
                                }) {
                                    Text(category.filterName)
                                        .font(.system(size: 14, weight: category == selectedCategory ? .semibold : .medium))
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 8)
                                        .background(category == selectedCategory ? AppColors.primaryColor : AppColors.lightGray)
                                        .foregroundColor(category == selectedCategory ? .white : AppColors.textColor)
                                        .cornerRadius(20)
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    .padding(.bottom, 15)
                    
                    // Error message
                    if let errorMessage = noteService.errorMessage {
                        Text(errorMessage)
                            .foregroundColor(.red)
                            .padding(.horizontal, 20)
                            .padding(.bottom, 10)
                    }
                    
                    // Notes list
                    if noteService.isLoading {
                        VStack {
                            ProgressView()
                                .scaleEffect(1.5)
                                .padding()
                            Text("Loading notes...")
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if filteredNotes.isEmpty {
                        VStack(spacing: 16) {
                            Image(systemName: "doc.text")
                                .font(.system(size: 50))
                                .foregroundColor(.gray)
                            
                            if selectedFolder != nil {
                                Text("No notes in this folder")
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundColor(.secondary)
                            } else if searchText.isEmpty {
                                Text("No notes yet")
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundColor(.secondary)
                                
                                Text("Create your first note to get started!")
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
                            } else {
                                Text("No notes found")
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundColor(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 16) {
                                ForEach(filteredNotes) { note in
                                    NavigationLink(value: note) {
                                        NoteCard(note: note)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(PlainButtonStyle())
                                    .contextMenu {
                                        Button(role: .destructive) {
                                            noteService.deleteNote(note)
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.bottom, 16)
                        }
                    }
                    
                    Spacer()
                    
                    // Bottom buttons
                    VStack(spacing: 12) {
                        HStack(spacing: 14) {
                            Button(action: {
                                openIfAllowed { isNerdlySheetPresented.toggle() }
                            }) {
                                HStack(spacing: 8) {
                                    Image(systemName: "sparkles")
                                        .font(.system(size: 16, weight: .medium))
                                    Text("Nerdly AI")
                                        .font(.system(size: 16, weight: .medium))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(AppColors.primaryColor)
                                .foregroundColor(.white)
                                .cornerRadius(16)
                                .shadow(color: AppColors.primaryColor.opacity(0.3), radius: 5, x: 0, y: 3)
                            }
                            
                            Button(action: {
                                openIfAllowed { isNoteSheetPresented.toggle() }

                                
                                
                            }) {
                                HStack(spacing: 8) {
                                    Image(systemName: "plus")
                                        .font(.system(size: 16, weight: .medium))
                                    Text("New Note")
                                        .font(.system(size: 16, weight: .medium))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(AppColors.secondaryColor)
                                .foregroundColor(.white)
                                .cornerRadius(16)
                                .shadow(color: AppColors.secondaryColor.opacity(0.3), radius: 5, x: 0, y: 3)
                            }
                        }
                        
                        if !isPro {
                        
                        Button(action: {
                            Superwall.shared.register(placement: "campaign_trigger")
                        }) {
                            HStack(spacing: 8) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 14))
                                    .foregroundColor(AppColors.primaryColor)
                                Text("Upgrade to Premium")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(AppColors.primaryColor)
                            }
                            .padding(.vertical, 10)
                            .padding(.horizontal, 20)
                            .background(AppColors.primaryColor.opacity(0.1))
                            .cornerRadius(20)
                        }
                        
                    }
                    
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 24)
                            .fill(Color.white)
                            .shadow(color: Color.black.opacity(0.05), radius: 10, x: 0, y: -5)
                    )
                }
            }.onAppear{
                Task {
                    isPro = await isProUser()
                    await loadProfiles()
                    await fetchNotes()
                    await profileStore.fetchCurrentUserProfile()
                }
            }
            .navigationDestination(for: Note.self) { note in
                NoteDetailView(noteId: note.id)
            }
            .sheet(isPresented: $isNoteSheetPresented, onDismiss: {
                // show the note that was just created
                noteService.fetchNotes()
                fetchNotes()
            }) {
                CreateNoteSheet(isSheetPresented: $isNoteSheetPresented, noteService: noteService)
                    .presentationDragIndicator(.visible)
                    .presentationDetents([.large])
                    .presentationCornerRadius(30)
            }
            .sheet(isPresented: $isNerdlySheetPresented) {
                NerdlyAISheet(isSheetPresented: $isNerdlySheetPresented)
                    .presentationDragIndicator(.visible)
                    .presentationDetents([.large])
                    .presentationCornerRadius(30)
            }
            .refreshable {
                noteService.fetchNotes()
                noteService.fetchFolders()
            }
            .animation(.easeInOut(duration: 0.2), value: showingFolders)
        }
    }
    
    /// Opens a creation sheet for subscribers (the subscription is re-checked, so a purchase made a moment ago
    /// counts), otherwise shows the paywall.
    private func openIfAllowed(_ open: @escaping () -> Void) {
        if currentNotes < freeNoteLimit || isPro || Self.paywallBypassedForTesting {
            open()
            return
        }
        Task {
            let pro = await isProUser()
            await MainActor.run {
                isPro = pro
                if pro { open() } else { Superwall.shared.register(placement: "campaign_trigger") }
            }
        }
    }

    /// Debug builds only: the launch argument -NerdlyTestBypassPaywall lets the simulator tests create notes.
    static var paywallBypassedForTesting: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-NerdlyTestBypassPaywall")
        #else
        return false
        #endif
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
    
    private func fetchNotes() {
        Task {
            do {
                
                
                let user = try await supabase.auth.session.user
                print("User ID: \(user.id.uuidString)")
                
                let response = try await supabase
                    .from("notes")
                    .select()
                    .eq("user_id", value: user.id.uuidString)
                    .order("created_at", ascending: false)
                    .execute()
                
                print("response.first")
                print(response)
                print(response.data)
                print(response.value)
                
                let data = response.data
                let decoder = JSONDecoder()
                decoder.keyDecodingStrategy = .useDefaultKeys
                var decodedNotes = try decoder.decode([DatabaseNote].self, from: data)
                
                print("decodedNotes.count")
                print(decodedNotes.count)
                currentNotes = decodedNotes.count
                
            }
        }
    }
    
    func loadProfiles() async {
        do {
            
            let userId = supabase.auth.currentUser?.id
            
            
            let profileResult: [Profile] = try await supabase
                .from("profiles")
                .select()
                .eq("id", value: userId)
                .execute()
                .value
            

            await MainActor.run {
                self.profiles = profileResult
                Home.globalProfiles = profileResult
            }
        } catch {
            print("Error fetching profiles: \(error)")
        }
    }
    
    
}

// New folder dropdown view
struct FolderDropdownView: View {
    let folders: [DatabaseFolder]
    @Binding var selectedFolder: DatabaseFolder?
    let onFolderSelected: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // All Notes option (default)
            Button(action: {
                selectedFolder = nil
                onFolderSelected()
            }) {
                HStack {
                    Image(systemName: "tray.fill")
                        .foregroundColor(selectedFolder == nil ? AppColors.primaryColor : .gray)
                    
                    Text("All Notes")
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
        .background(Color.white)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.1), radius: 5, x: 0, y: 2)
    }
}

struct CreateNoteSheet: View {
    @Binding var isSheetPresented: Bool
    let noteService: NoteService
    @State private var showingCreateForm = false
    @State private var selectedNoteType: Note.NoteType = .text
    @State private var selectedAudioAction: AudioAction?
    
    @State private var currentUserId: UUID?
    @State private var currentFolderId: UUID?
    
    enum AudioAction {
        case record
        case upload
    }
    
    let noteOptions: [NoteOption] = [
        NoteOption(
            icon: "mic.fill",
            title: "Record Audio",
            description: "Record lectures, thoughts, or any audio",
            color: AppColors.primaryColor,
            noteType: .audio
        ),
        NoteOption(
            icon: "waveform",
            title: "Upload Audio",
            description: "Import audio files from your device",
            color: AppColors.secondaryColor,
            noteType: .audio
        ),
        NoteOption(
            icon: "camera.fill",
            title: "Capture Image or Text",
            description: "Take photos of notes, books, or whiteboards",
            color: AppColors.primaryColor,
            noteType: .image
        ),
        NoteOption(
            icon: "play.rectangle.fill",
            title: "YouTube Video",
            description: "Learn from videos and create notes",
            color: AppColors.secondaryColor,
            noteType: .video
        ),
        NoteOption(
            icon: "doc.on.doc.fill",
            title: "Copy Text",
            description: "Copy and paste text from any source",
            color: AppColors.primaryColor,
            noteType: .text
        ),
        NoteOption(
            icon: "doc.fill",
            title: "PDF Document or Book",
            description: "Import PDFs, textbooks or articles",
            color: AppColors.secondaryColor,
            noteType: .pdf
        )
    ]
    
    var body: some View {
        NavigationStack {
            ZStack {
                AppColors.thirdColor.ignoresSafeArea()
                
                if showingCreateForm {
                    createFormContent
                } else {
                    VStack(spacing: 0) {
                        // Header
                        HStack {
                            Text("Create Note")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundColor(AppColors.textColor)
                            
                            Spacer()
                            
                            Button(action: {
                                isSheetPresented = false
                            }) {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 26))
                                    .foregroundColor(AppColors.primaryColor.opacity(0.8))
                            }
                        }
                        .padding(.horizontal, 24)
                        .padding(.top, 20)
                        .padding(.bottom, 16)
                        
                        Text("How would you like to create your note?")
                            .font(.system(size: 16))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 24)
                            .padding(.bottom, 20)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        
                        // Options grid
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                            ForEach(noteOptions) { option in
                                Button(action: {
                                    handleOptionSelection(option)
                                }) {
                                    VStack(alignment: .leading, spacing: 12) {
                                        ZStack {
                                            Circle()
                                                .fill(option.color.opacity(0.15))
                                                .frame(width: 50, height: 50)
                                            
                                            Image(systemName: option.icon)
                                                .font(.system(size: 22))
                                                .foregroundColor(option.color)
                                        }
                                        
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(option.title)
                                                .font(.system(size: 16, weight: .semibold))
                                                .foregroundColor(AppColors.textColor)
                                                .lineLimit(1)
                                            
                                            Text(option.description)
                                                .font(.system(size: 13))
                                                .foregroundColor(.secondary)
                                                .lineLimit(2)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                    }
                                    .padding(16)
                                    .background(Color.white)
                                    .cornerRadius(16)
                                    .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                        }
                        .padding(.horizontal, 20)
                        
                        Spacer()
                    }
                }
            }
        }.onAppear {
            Task {
                await fetchCurrentUser()
            }
        }
    }
    
    @ViewBuilder
    private var createFormContent: some View {
        switch selectedNoteType {
        case .audio:
            if selectedAudioAction == .record {
                AudioRecordingView(
                    noteService: noteService,
                    userId: currentUserId ?? UUID(),
                    folderId: currentFolderId, // Can be nil
                    onCancel: {
                        showingCreateForm = false
                        selectedAudioAction = nil
                    },
                    onSave: {_ in
                        showingCreateForm = false
                        selectedAudioAction = nil
                        isSheetPresented = false
                    }
                )
            } else if selectedAudioAction == .upload {
                AudioUploadView(
                    noteService: noteService,
                    userId: currentUserId ?? UUID(),
                    folderId: currentFolderId, // Can be nil
                    onCancel: {
                        showingCreateForm = false
                        selectedAudioAction = nil
                    },
                    onSave: {_ in
                        showingCreateForm = false
                        selectedAudioAction = nil
                        isSheetPresented = false
                    }
                )
            } else {
                // Fallback to regular form if no audio action selected
                CreateNoteForm(
                    noteType: selectedNoteType,
                    noteService: noteService,
                    onCancel: {
                        showingCreateForm = false
                        selectedAudioAction = nil
                    },
                    onSave: {
                        showingCreateForm = false
                        selectedAudioAction = nil
                        isSheetPresented = false
                    }
                )
            }
        case .image:
            ImageCaptureView(
                noteService: noteService,
                onCancel: {
                    showingCreateForm = false
                },
                onSave: {_ in 
                    showingCreateForm = false
                    isSheetPresented = false
                }
            )
        case .pdf:
            PDFUploadView(
                noteService: noteService,
                onCancel: {
                    showingCreateForm = false
                },
                onSave: {
                    showingCreateForm = false
                    isSheetPresented = false
                }
            )
        case .video:
            YouTubeVideoView(
                noteService: noteService,
                onCancel: {
                    showingCreateForm = false
                },
                onSave: {
                    showingCreateForm = false
                    isSheetPresented = false
                }
            )
        default:
            CreateNoteForm(
                noteType: selectedNoteType,
                noteService: noteService,
                onCancel: {
                    showingCreateForm = false
                    selectedAudioAction = nil
                },
                onSave: {
                    showingCreateForm = false
                    selectedAudioAction = nil
                    isSheetPresented = false
                }
            )
        
        }
    }
    
    private func fetchCurrentUser() async {
        do {
            let user = try await SupabaseManager.shared.client.auth.session.user
            await MainActor.run {
                self.currentUserId = user.id
                // Set folder if needed - could be from selected folder in parent view
            }
        } catch {
            print("Error fetching current user: \(error)")
        }
    }
    
    private func handleOptionSelection(_ option: NoteOption) {
        selectedNoteType = option.noteType
        
        if option.noteType == .audio {
            // Determine which audio action based on the option title
            if option.title == "Record Audio" {
                selectedAudioAction = .record
            } else if option.title == "Upload Audio" {
                selectedAudioAction = .upload
            }
        } else {
            selectedAudioAction = nil
        }
        
        showingCreateForm = true
    }
}

struct CreateNoteForm: View {
    let noteType: Note.NoteType
    let noteService: NoteService
    let onCancel: () -> Void
    let onSave: () -> Void
    
    @State var title = ""
    @State var content = ""
    @State var tags = ""
    @State var isCreating = false
    
    @State private var showingProcessingView = false
    
    let userId = supabase.auth.currentUser?.id
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Button("Cancel") {
                    onCancel()
                }
                .foregroundColor(AppColors.primaryColor)
                
                Spacer()
                
                Text("New \(noteType.rawValue)")
                    .font(.system(size: 18, weight: .semibold))
                
                Spacer()
                
                Button("Save") {
                    createNote()
                }
                .foregroundColor(AppColors.primaryColor)
                .disabled(title.isEmpty || isCreating)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .background(Color.white)
            
            // Form content
            ScrollView {
                VStack(spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Title (Required)")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(AppColors.textColor)
                        
                        TextField("Enter note title...", text: $title)
                            .padding(12)
                            .background(AppColors.lightGray)
                            .cornerRadius(10)
                    }
                    
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Content")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(AppColors.textColor)
                        
                        TextEditor(text: $content)
                            .frame(minHeight: 200)
                            .padding(12)
                            .background(AppColors.lightGray)
                            .cornerRadius(10)
                    }
                    
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Tags (comma separated)")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(AppColors.textColor)
                        
                        TextField("e.g., Science, Physics, Quantum", text: $tags)
                            .padding(12)
                            .background(AppColors.lightGray)
                            .cornerRadius(10)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
            }
        }.fullScreenCover(isPresented: $showingProcessingView) {
            if !content.isEmpty {
                NoteProcessingView(
                    request: createProcessingRequest(with: content),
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
        .background(AppColors.thirdColor)
    }
    
    private func createProcessingRequest(with response: String) -> NoteProcessingRequest {
//        let tagArray = tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        
        return NoteProcessingRequest(
            title: title,
            originalContent: content,
            noteType: .text,
//            tags: tagArray,
            iconName: "text.alignleft",
            colorHex: "#007AFF"
//            sourceUrl: youtubeURL
//            transcriptData: response
//            folderId: folderId
        )
    }
    
    private func createNote() {
        showingProcessingView = true
    }
    
    private func iconForType(_ type: Note.NoteType) -> String {
        switch type {
        case .audio: return "waveform"
        case .text: return "doc.text"
        case .image: return "photo"
        case .video: return "play.rectangle"
        case .pdf: return "doc.fill"
        case .mixed: return "doc.fill"
        }
    }
}


// MARK: - Main View
struct NerdlyAISheet: View {
    @Binding var isSheetPresented: Bool
    @State private var inputText = ""
    @State private var isThinking = false
    @State private var chatMessages: [ChatMessage] = []
    @State private var aiService = GeneralAIService()
    
    var body: some View {
        ZStack {
            AppColors.thirdColor.ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Header
                header
                
                // Chat Messages Area
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 16) {
                            // Welcome message (only show when no chat history)
                            if chatMessages.isEmpty {
                                welcomeMessage
                            }
                            
                            // Chat messages
                            ForEach(chatMessages) { message in
                                ChatBubble(message: message)
                                    .id(message.id)
                            }
                            
                            // Thinking indicator
                            if isThinking {
                                thinkingIndicator
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                    }
                    .onChange(of: chatMessages.count) { _ in
                        if let lastMessage = chatMessages.last {
                            withAnimation(.easeOut(duration: 0.3)) {
                                proxy.scrollTo(lastMessage.id, anchor: .bottom)
                            }
                        }
                    }
                    .onChange(of: isThinking) { thinking in
                        if thinking {
                            // Scroll when thinking starts
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                withAnimation(.easeOut(duration: 0.3)) {
                                    proxy.scrollTo("thinking", anchor: .bottom)
                                }
                            }
                        }
                    }
                }
                
                // Input area
                inputArea
            }
        }
        .onAppear {
            // Initialize any setup if needed
        }
    }
    
    // MARK: - Header
    private var header: some View {
        HStack {
            Image(systemName: "sparkles")
                .font(.system(size: 20))
                .foregroundColor(AppColors.primaryColor)
            
            Text("Nerdly AI")
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(AppColors.textColor)
            
            Spacer()
            
            // Clear chat button (appears when there are messages)
            if !chatMessages.isEmpty {
                Button(action: clearChat) {
                    Image(systemName: "trash.circle.fill")
                        .font(.system(size: 22))
                        .foregroundColor(AppColors.primaryColor.opacity(0.6))
                }
                .padding(.trailing, 8)
            }
            
            Button(action: {
                isSheetPresented = false
            }) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 26))
                    .foregroundColor(AppColors.primaryColor.opacity(0.8))
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .padding(.bottom, 16)
    }
    
    // MARK: - Welcome Message
    private var welcomeMessage: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Hello! I'm Nerdly, your learning companion.")
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(AppColors.textColor)
            
            Text("I can help you understand concepts, simplify complex topics, and generate study materials using the Feynman technique.")
                .font(.system(size: 16))
                .foregroundColor(.secondary)
            
            VStack(alignment: .leading, spacing: 10) {
                Text("Try asking me:")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(AppColors.textColor)
                
                ForEach(getSuggestions(), id: \.self) { suggestion in
                    Button(action: {
                        inputText = suggestion
                    }) {
                        Text(suggestion)
                            .font(.system(size: 14))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(AppColors.primaryColor.opacity(0.1))
                            .foregroundColor(AppColors.primaryColor)
                            .cornerRadius(16)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }
            .padding(16)
            .background(Color.white)
            .cornerRadius(16)
        }
        .padding(16)
        .background(Color.white)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
    }
    
    // MARK: - Thinking Indicator
    private var thinkingIndicator: some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(.system(size: 16))
                .foregroundColor(AppColors.primaryColor)
                .rotationEffect(.degrees(isThinking ? 360 : 0))
                .animation(.linear(duration: 2).repeatForever(autoreverses: false), value: isThinking)
            
            Text("Thinking...")
                .font(.system(size: 16))
                .foregroundColor(.secondary)
        }
        .padding(16)
        .background(Color.white)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 2, x: 0, y: 1)
        .id("thinking") // For scroll targeting
    }
    
    // MARK: - Input Area
    private var inputArea: some View {
        VStack(spacing: 12) {
            HStack(alignment: .bottom, spacing: 10) {
                // Text input field
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $inputText)
                        .frame(minHeight: 40, maxHeight: 100)
                        .padding(10)
                        .background(Color.clear)
                    
                    if inputText.isEmpty {
                        Text("Ask me anything...")
                            .foregroundColor(.gray)
                            .padding(.leading, 14)
                            .padding(.top, 18)
                            .allowsHitTesting(false)
                    }
                }
                .background(AppColors.lightGray)
                .cornerRadius(20)
                
                // Send button
                Button(action: sendMessage) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 34))
                        .foregroundColor(inputText.isEmpty ? .gray : AppColors.primaryColor)
                }
                .disabled(inputText.isEmpty || isThinking)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(Color.white)
        .cornerRadius(24, corners: [.topLeft, .topRight])
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: -2)
    }
    
    // MARK: - Helper Methods
    private func getSuggestions() -> [String] {
        return [
            "Explain quantum entanglement in simple terms",
            "Create a summary of my biology lecture",
            "Generate quiz questions about photosynthesis",
            "Help me understand calculus derivatives",
            "What is machine learning?",
            "Explain the water cycle"
        ]
    }
    
    private func sendMessage() {
        guard !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        
        let userMessage = ChatMessage(
            content: inputText.trimmingCharacters(in: .whitespacesAndNewlines),
            isUser: true,
            timestamp: Date()
        )
        
        chatMessages.append(userMessage)
        let currentInput = inputText
        inputText = ""
        isThinking = true
        
        Task {
            let response = await aiService.getChatResponse(userMessage: currentInput)
            
            await MainActor.run {
                isThinking = false
                let aiMessage = ChatMessage(
                    content: response,
                    isUser: false,
                    timestamp: Date()
                )
                chatMessages.append(aiMessage)
            }
        }
    }
    
    private func clearChat() {
        withAnimation(.easeInOut(duration: 0.3)) {
            chatMessages.removeAll()
        }
    }
}


// MARK: - General AI Service
class GeneralAIService: ObservableObject {
    
    func getChatResponse(userMessage: String) async -> String {
        let systemPrompt = """
        You are Nerdly, an AI learning companion specialized in education and tutoring. Your mission is to help students learn and understand complex topics using clear, simple explanations.
        
        Key principles:
        1. Use the Feynman Technique - explain complex ideas in simple terms
        2. Be encouraging and supportive
        3. Break down complex topics into digestible parts
        4. Provide examples and analogies when helpful
        5. Ask clarifying questions when needed
        6. Focus on understanding, not just memorization
        7. Adapt your explanation style to the topic complexity
        
        Always aim to make learning enjoyable and accessible. If a topic is very complex, offer to explain it step-by-step or at different levels of detail.
        """
        
        let requestBody: [String: Any] = [
            "model": "gpt-4.1-mini-2025-04-14",
            "messages": [
                [
                    "role": "system",
                    "content": systemPrompt
                ],
                [
                    "role": "user",
                    "content": userMessage
                ]
            ],
            "max_tokens": 1000,
            "temperature": 0.7
        ]
        
        do {
            let response = await makeOpenAIRequest(body: requestBody)
            if let choices = response["choices"] as? [[String: Any]],
               let firstChoice = choices.first,
               let message = firstChoice["message"] as? [String: Any],
               let content = message["content"] as? String {
                return content.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        } catch {
            print("Error getting AI response: \(error)")
        }
        
        // Fallback response with educational tone
        return "I'm having trouble processing your request right now, but I'd love to help you learn! Could you try rephrasing your question, or ask me about a specific topic you'd like to understand better?"
    }
    
    func generateStudyQuestions(topic: String) async -> [String] {
        let prompt = """
        Generate 6 thoughtful study questions about "\(topic)" that would help a student understand and remember the key concepts. 
        The questions should:
        1. Encourage deep thinking
        2. Cover different aspects of the topic
        3. Be suitable for self-study
        4. Promote understanding rather than memorization
        
        Return as a JSON array of strings.
        """
        
        let requestBody: [String: Any] = [
            "model": "gpt-4",
            "messages": [
                [
                    "role": "system",
                    "content": "You are an educational assistant that creates study questions. Always respond with valid JSON."
                ],
                [
                    "role": "user",
                    "content": prompt
                ]
            ],
            "max_tokens": 500,
            "temperature": 0.7
        ]
        
        do {
            let response = await makeOpenAIRequest(body: requestBody, json: true)
            if let choices = response["choices"] as? [[String: Any]],
               let firstChoice = choices.first,
               let message = firstChoice["message"] as? [String: Any],
               let text = message["content"] as? String,
               let data = text.data(using: .utf8),
               let questions = try? JSONSerialization.jsonObject(with: data) as? [String] {
                return questions
            }
        } catch {
            print("Error generating study questions: \(error)")
        }
        
        // Fallback questions
        return [
            "What are the main concepts related to \(topic)?",
            "How would you explain \(topic) to someone who's never heard of it?",
            "What are the most important aspects of \(topic) to remember?",
            "How does \(topic) connect to other things you've learned?",
            "What questions do you still have about \(topic)?",
            "Can you think of a real-world example of \(topic)?"
        ]
    }
    
    /// Claude via apps-api (OpenAI-shaped request and reply; no API key in the app).
    private func makeOpenAIRequest(body: [String: Any], json: Bool = false) async -> [String: Any] {
        await AppsAPI.chat(body, json: json)
    }
}



// Preview
struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
//            Home()
        }
    }
}
