import SwiftUI
import Supabase
import AVFoundation
import Combine

struct Note: Identifiable, Hashable, Codable {
    var id: UUID = UUID()
    var title: String
    var content: String
    var date: String
    var icon: String
    var folderId: UUID?
    var tags: [String]
    var colorHex: String
    var sourceUrl: String?
    var type: NoteType
    var summary: String?
    

    // Computed property for actual Color
    var color: Color {
        Color(hex: colorHex)
    }

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case content = "original_text_content"
        case date = "created_at_app"
        case icon = "icon_name"
        case folderId = "folder_id"
        case tags
        case colorHex = "color_hex"
        case sourceUrl = "source_url"
        case type = "note_type"
        case summary
    }

    enum NoteType: String, CaseIterable, Codable {
        case mixed = "All"
        case audio = "Audio"
        case text = "Text"
        case image = "Images"
        case video = "Videos"
        case pdf = "PDFs"
        
        var filterName: String {
            return self.rawValue
        }
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: Note, rhs: Note) -> Bool {
        lhs.id == rhs.id
    }
}


struct NoteOption: Identifiable {
    var id = UUID()
    var icon: String
    var title: String
    var description: String
    var color: Color
    var noteType: Note.NoteType
}

struct DatabaseNote: Codable, Identifiable {
    let id: UUID
    let title: String
    let original_text_content: String // Changed from content to match the API
    let created_at: String
    let updated_at: String
    var user_id: UUID
    var tags: [String]?
    let note_type: String?
    let icon_name: String? // Changed from icon to match the API
    let color_hex: String?
    let summary: String?
    let folder_id: UUID?
    // We need to handle this differently for Encodable conformance
    let main_structured_content: String? // Changed to String for JSON serialization
    let simplified_explanation: String?
    let source_url: String?
    let uploaded_file_path: String?
    let created_at_app: String?
    
    // Add CodingKeys to handle potential mismatches
    enum CodingKeys: String, CodingKey {
        case id
        case title
        case original_text_content // Changed from content to match the API
        case created_at
        case updated_at
        case user_id
        case tags
        case note_type
        case icon_name // Changed from icon to match the API
        case color_hex
        case summary
        case folder_id
        case main_structured_content
        case simplified_explanation
        case source_url
        case uploaded_file_path
        case created_at_app
    }
    
    // Custom initializer to handle optional values
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        original_text_content = try container.decode(String.self, forKey: .original_text_content)
        created_at = try container.decode(String.self, forKey: .created_at)
        updated_at = try container.decode(String.self, forKey: .updated_at)
        
        // Handle user_id in string format
        if let userIdString = try? container.decode(String.self, forKey: .user_id),
           let uuid = UUID(uuidString: userIdString) {
            user_id = uuid
        } else {
            user_id = try container.decode(UUID.self, forKey: .user_id)
        }
        
        // Handle null values
        tags = try container.decodeIfPresent([String].self, forKey: .tags)
        note_type = try container.decodeIfPresent(String.self, forKey: .note_type)
        icon_name = try container.decodeIfPresent(String.self, forKey: .icon_name)
        color_hex = try container.decodeIfPresent(String.self, forKey: .color_hex)
        summary = try container.decodeIfPresent(String.self, forKey: .summary)
        folder_id = try container.decodeIfPresent(UUID.self, forKey: .folder_id)
        
        // Handle structured content (this needs special handling as it's JSON)
        if let mainContentString = try? container.decodeIfPresent(String.self, forKey: .main_structured_content) {
            main_structured_content = mainContentString
        } else {
            main_structured_content = nil
        }
        
        simplified_explanation = try container.decodeIfPresent(String.self, forKey: .simplified_explanation)
        source_url = try container.decodeIfPresent(String.self, forKey: .source_url)
        uploaded_file_path = try container.decodeIfPresent(String.self, forKey: .uploaded_file_path)
        created_at_app = try container.decodeIfPresent(String.self, forKey: .created_at_app)
    }
    
    // Standard initializer
    init(id: UUID, title: String, original_text_content: String, created_at: String, updated_at: String, user_id: UUID,
         tags: [String]? = nil, note_type: String? = nil, icon_name: String? = nil, color_hex: String? = nil,
         summary: String? = nil, folder_id: UUID? = nil, main_structured_content: String? = nil,
         simplified_explanation: String? = nil, source_url: String? = nil, uploaded_file_path: String? = nil,
         created_at_app: String? = nil) {
        self.id = id
        self.title = title
        self.original_text_content = original_text_content
        self.created_at = created_at
        self.updated_at = updated_at
        self.user_id = user_id
        self.tags = tags
        self.note_type = note_type
        self.icon_name = icon_name
        self.color_hex = color_hex
        self.summary = summary
        self.folder_id = folder_id
        self.main_structured_content = main_structured_content
        self.simplified_explanation = simplified_explanation
        self.source_url = source_url
        self.uploaded_file_path = uploaded_file_path
        self.created_at_app = created_at_app
    }
    
    // Convert to app Note model
    func toAppNote() -> Note {
        let noteType = Note.NoteType(rawValue: note_type ?? "All") ?? .mixed
        let hex = color_hex ?? AppColors.primaryColor.toHex()
        let icon = icon_name ?? "doc.fill"
        let displayDate = created_at_app ?? formatDate(created_at)
        let srcUrl = source_url ?? "source_utl"

        return Note(
            id: id,
            title: title,
            content: original_text_content,
            date: displayDate,
            icon: icon,
            tags: tags ?? [],
            colorHex: hex,
            sourceUrl: srcUrl,
            type: noteType,
            summary: summary
        )
    }
    
    private func formatDate(_ dateString: String) -> String {
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: dateString) {
            let displayFormatter = DateFormatter()
            displayFormatter.dateStyle = .medium
            return displayFormatter.string(from: date)
        }
        return dateString
    }
}

struct DatabaseTag: Codable, Identifiable {
    let id: UUID
    let name: String
    let color_hex: String?
    let created_at: String
}

struct DatabaseNoteTags: Codable, Identifiable {
    var id = UUID()
    let note_id: UUID
    let tag_id: UUID
}

struct DatabaseFolder: Codable, Identifiable {
    
    
    let id: UUID
    let name: String
    let created_at: String
    var user_id = supabase.auth.currentUser?.id
}

struct NoteDetailView: View {
    @Environment(\.presentationMode) var presentationMode
    @EnvironmentObject var noteManager: NoteManager
    @State private var selectedTab = 0
    @State private var showMoreOptions = false
    @State private var showAIChat = false
    @State private var showFolderSheet = false
    @State private var assignedFolder: DatabaseFolder? = nil
    @StateObject private var audioManager = AudioManager()
    @StateObject private var quizManager = QuizManager(supabase: supabase)
    
    
    let userId = supabase.auth.currentUser?.id
    
    let noteId: UUID
    let tabs = ["Note", "Transcript", "Quiz", "Flashcards"]
    
//    @StateObject private var flashcardManager = FlashcardManager(noteId: noteId)
    
    @StateObject private var flashcardManager: FlashcardManager

        init(noteId: UUID) {
            self.noteId = noteId
            _flashcardManager = StateObject(wrappedValue: FlashcardManager(noteId: noteId))
        }
    
    // Computed property to get note from manager
    private var note: Note? {
        return noteManager.selectedNote
    }
    
    @State var noteMindMove = false
    
    // Loading state indicator
    @State private var isLoading = true
    
    var body: some View {
        ZStack(alignment: .bottom) {
            // Background color
            AppColors.thirdColor.ignoresSafeArea()
            
            if isLoading {
                loadingView
            } else if let note = note {
                noteContentView(note: note)
            } else {
                errorView
            }
        }
        .navigationBarBackButtonHidden(true)
        .navigationBarItems(
            leading: backButton
//            trailing: moreOptionsButton
        )
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showAIChat) {
            if let note = note {
                NoteNerdlyAISheet(isSheetPresented: $showAIChat, note: note)
            }
        }
        .onAppear {
            loadData()
        }
    }
    
    private func loadData() {
        isLoading = true
        
        
        // Load note details from Supabase
        noteManager.loadNote(id: noteId)
        
        // Use Combine to track when note loading is complete
        noteManager.$isLoading
            .dropFirst() // Skip initial value
            .sink { loading in
                if !loading {
                    if noteManager.selectedNote != nil {
                        setupAudio()
                        loadQuizData()
                        loadFlashcardData()
                    }
                    self.isLoading = false
                }
            }
            .store(in: &flashcardManager.cancellables) // Store in an existing cancellable set
        
        noteManager.$isLoading
                .dropFirst() // Skip initial value
                .sink { loading in
                    if !loading {
                        if let selectedNote = noteManager.selectedNote {
                            setupAudio()
                            loadQuizData()
                            loadFlashcardData()
                            
                            // Load folder information if applicable
                            if let folderId = selectedNote.folderId {
                                loadFolderInfo(folderId: folderId)
                            }
                        }
                        self.isLoading = false
                    }
                }
                .store(in: &flashcardManager.cancellables) // Store in an existing cancellable set
    }
    
    private func loadFolderInfo(folderId: UUID) {
        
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
                        self.assignedFolder = folder
                    }
                }
            } catch {
                print("Failed to load folder info: \(error)")
            }
        }
    }
    
    // MARK: - View Components
    
    private var loadingView: some View {
        VStack {
            ProgressView()
                .scaleEffect(1.5)
                .padding()
            Text("Loading note details...")
                .foregroundColor(.secondary)
        }
    }
    
    private var errorView: some View {
        VStack(spacing: 20) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 50))
                .foregroundColor(.orange)
            
            Text(noteManager.errorMessage ?? "Unable to load note")
                .font(.headline)
                .multilineTextAlignment(.center)
            
            Button("Try Again") {
                loadData()
            }
            .padding()
            .background(AppColors.primaryColor)
            .foregroundColor(.white)
            .cornerRadius(10)
        }
        .padding()
    }
    
    private func noteContentView(note: Note) -> some View {
        VStack(spacing: 0) {
            // Main content
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    headerSection(note: note)
                    quickActionButtons(note: note)
                    tabSelector(note: note)
                    
                    // Tool buttons
                    learningToolsSection(note: note)
                    
                    // Extra space for floating button
                    Spacer(minLength: 100)
                }
                .padding(20)
            }
            
            // Floating "Start Test" button
            floatingTestButton
        }
    }
    
    // MARK: - Header Section
    private func headerSection(note: Note) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                // Icon with background
                ZStack {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(note.color.opacity(0.15))
                        .frame(width: 60, height: 60)
                    
                    Image(systemName: note.icon)
                        .font(.system(size: 26))
                        .foregroundColor(note.color)
                }
                
                VStack(alignment: .leading, spacing: 8) {
                    Text(note.title)
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(AppColors.textColor)
                    
                    Text(note.date)
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                    
                    // Show folder if assigned
                    if let folder = assignedFolder {
                        HStack(spacing: 4) {
                            Image(systemName: "folder.fill")
                                .font(.system(size: 12))
                                .foregroundColor(note.color)
                            
                            Text(folder.name)
                                .font(.system(size: 14))
                                .foregroundColor(note.color)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(note.color.opacity(0.1))
                        .cornerRadius(8)
                    }
                }
            }
            
            // Tags row
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(note.tags, id: \.self) { tag in
                        TagView(tag: tag, color: note.color)
                    }
                }
            }
        }
        .padding(.bottom, 10)
    }
    
    // MARK: - Quick Action Buttons
    private func quickActionButtons(note: Note) -> some View {
        HStack(spacing: 10) {
            actionButton(
                icon: "folder",
                label: "Add to Folder",
                color: AppColors.secondaryColor,
                textColor: AppColors.textColor
            ) {
                showFolderSheet = true
            }
            
            actionButton(
                icon: "bubble.left.fill",
                label: "Ask Me!",
                color: AppColors.primaryColor,
                textColor: .white,
                gradient: true
            ) {
                showAIChat = true
            }
        }
        .padding(.bottom, 20)
        .sheet(isPresented: $showFolderSheet) {
            
                AddToFolderSheet(note: note) { folder in
                    self.assignedFolder = folder
                }
                .environmentObject(noteManager)
            
        }
    }
    
    // MARK: - Tab Selector
    private func tabSelector(note: Note) -> some View {
        VStack(spacing: 0) {
            // Custom segmented control
            HStack(spacing: 0) {
                ForEach(0..<tabs.count, id: \.self) { index in
                    Button(action: {
                        selectedTab = index
                    }) {
                        VStack(spacing: 8) {
                            Text(tabs[index])
                                .font(.system(size: 16, weight: selectedTab == index ? .semibold : .regular))
                                .foregroundColor(selectedTab == index ? AppColors.primaryColor : .gray)
                                .frame(maxWidth: .infinity)
                            
                            // Indicator
                            Rectangle()
                                .fill(selectedTab == index ? AppColors.primaryColor : Color.clear)
                                .frame(height: 3)
                                .cornerRadius(1.5)
                        }
                    }
                }
            }
            .padding(.horizontal, 6)
            
            // Content based on selected tab
            Group {
                tabContent.padding(.top, 20)
            }


        }
    }
    
    @ViewBuilder
    private var tabContent: some View {
        switch selectedTab {
        case 0:
            enhancedNoteTabContentSimplified(note: note!) // Use the enhanced version
        case 1:
            TranscriptTabView(audioManager: audioManager, noteId: note?.id ?? UUID())
        case 2:
            QuizTabView(quizManager: quizManager, noteColor: AppColors.primaryColor, userId: userId ?? UUID(), noteId: note?.id ?? UUID())
        case 3:
            FlashcardTabView(flashcardManager: flashcardManager, noteColor: AppColors.primaryColor)
        default:
            EmptyView()
        }
    }
    // MARK: - Learning Tools Section
    private func learningToolsSection(note: Note) -> some View {
        VStack(spacing: 16) {
            Text("Learning Tools")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(AppColors.textColor)
            
            HStack(spacing: 12) {
                toolButton(icon: "brain", label: "Mind Map", color: AppColors.primaryColor, isHighlighted: true, action: {
                    
                    noteMindMove = true
                }).background(NavigationLink("", destination: NoteMindMapView(noteId: note.id, noteTitle: note.title), isActive: $noteMindMove))
//                toolButton(icon: "arrow.left.arrow.right", label: "Translate", color: AppColors.secondaryColor)
            }
            
//            HStack(spacing: 12) {
//                toolButton(icon: "trophy", label: "Test History", color: AppColors.primaryColor)
//                toolButton(icon: "pencil", label: "Edit", color: AppColors.secondaryColor)
//            }
        }
        .padding(.top, 20)
    }
    
    // MARK: - Floating Test Button
    private var floatingTestButton: some View {
        VStack(spacing: 0) {
            Divider()
                .background(Color.gray.opacity(0.2))
            
            HStack {
                NavigationLink(destination: NerdlyQuestionView(
                    noteId: note?.id ?? UUID(),
                    userId: userId ?? UUID()
                )) {
                    HStack(spacing: 12) {
                        Image(systemName: "brain.head.profile")
                            .font(.system(size: 20))

                        Text("Start Nerdly Test")
                            .font(.system(size: 17, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(
                        LinearGradient(
                            gradient: Gradient(colors: [AppColors.primaryColor, AppColors.primaryColor.opacity(0.85)]),
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .foregroundColor(.white)
                    .cornerRadius(20)
                    .shadow(color: AppColors.primaryColor.opacity(0.3), radius: 10, x: 0, y: 5)
                }

            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(
                Color.white.opacity(0.95)
                    .cornerRadius(24, corners: [.topLeft, .topRight])
                    .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: -4)
            )
        }
    }
    
    // MARK: - Navigation Buttons
    private var backButton: some View {
        Button(action: {
            presentationMode.wrappedValue.dismiss()
        }) {
            HStack(spacing: 4) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                Text("Back")
                    .font(.system(size: 16, weight: .medium))
            }
            .foregroundColor(AppColors.primaryColor)
        }
    }
    
    private var moreOptionsButton: some View {
        Button(action: {
            showMoreOptions.toggle()
        }) {
            Image(systemName: "ellipsis")
                .rotationEffect(.degrees(90))
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(AppColors.primaryColor)
                .padding(.vertical, 12)
                .padding(.horizontal, 8)
                .background(AppColors.primaryColor.opacity(0.1))
                .cornerRadius(12)
        }
    }
    
    // MARK: - Setup Methods
    private func setupAudio() {
//        print(note)
//        print(note?.sourceUrl)
        audioManager.setupAudio(url: note?.sourceUrl ?? "")
    }
    
    private func loadQuizData() {
        // In the future, load from Supabase using the note ID
//        quizManager.loadSampleQuiz()
    }
    
    private func loadFlashcardData() {
        // Load flashcards from Supabase
        if let noteId = note?.id {
            flashcardManager.loadFlashcards(noteId: noteId)
        } else {
            flashcardManager.loadSampleFlashcards() // Fallback
        }
    }
    
    // MARK: - Note Tab Content
    private func noteTabContent(note: Note) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            // Summary
            VStack(alignment: .leading, spacing: 10) {
                Text("Summary")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(AppColors.textColor)
                
                Text(note.summary ?? "No summary available for this note.")
                    .font(.system(size: 16))
                    .lineSpacing(5)
                    .foregroundColor(Color.secondary)
            }
            .padding(16)
            .background(Color.white)
            .cornerRadius(16)
            .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
            
            // Note content
            VStack(alignment: .leading, spacing: 10) {
                Text("Content")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(AppColors.textColor)
                
                Text(note.content)
                    .font(.system(size: 16))
                    .lineSpacing(5)
                    .foregroundColor(Color.secondary)
            }
            .padding(16)
            .background(Color.white)
            .cornerRadius(16)
            .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
        }
    }
    
    // MARK: - Helper Views
    private func conceptView(title: String, description: String, noteColor: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Circle()
                    .fill(noteColor)
                    .frame(width: 8, height: 8)
                
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(noteColor)
            }
            
            Text(description)
                .font(.system(size: 16))
                .foregroundColor(Color.secondary)
                .lineSpacing(4)
                .padding(.leading, 18)
        }
        .padding(16)
        .background(Color.white)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
    }
    
    private func actionButton(icon: String, label: String, color: Color, textColor: Color, gradient: Bool = false, action: @escaping () -> Void = {}) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 14))
                
                Text(label)
                    .font(.system(size: 14, weight: .medium))
            }
            .foregroundColor(textColor)
            .padding(.vertical, 10)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            .background(
                Group {
                    if gradient {
                        LinearGradient(
                            gradient: Gradient(colors: [color, color.opacity(0.8)]),
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    } else {
                        color.opacity(0.15)
                    }
                }
            )
            .cornerRadius(12)
        }
    }
    
    private func toolButton(
        icon: String,
        label: String,
        color: Color,
        isHighlighted: Bool = false,
        action: (() -> Void)? = nil
    ) -> some View {
        Button(action: {
            action?() // Safe call: executes only if action is not nil
        }) {
            VStack(spacing: 10) {
                // Icon
                Image(systemName: icon)
                    .font(.system(size: 20))
                    .foregroundColor(isHighlighted ? .white : color)
                    .frame(width: 48, height: 48)
                    .background(isHighlighted ? color : color.opacity(0.15))
                    .cornerRadius(16)

                // Label
                Text(label)
                    .font(.system(size: 14, weight: isHighlighted ? .medium : .regular))
                    .foregroundColor(isHighlighted ? color : AppColors.textColor)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(PlainButtonStyle())
    }

}

// MARK: - Extensions
extension View {
    func cornerRadius(_ radius: CGFloat, corners: UIRectCorner) -> some View {
        clipShape(RoundedCorner(radius: radius, corners: corners))
    }
}

struct RoundedCorner: Shape {
    var radius: CGFloat = .infinity
    var corners: UIRectCorner = .allCorners
    
    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(
            roundedRect: rect,
            byRoundingCorners: corners,
            cornerRadii: CGSize(width: radius, height: radius)
        )
        return Path(path.cgPath)
    }
}


// MARK: - StudyProgress Model
struct StudyProgress {
    var totalReviewed: Int = 0
    var correctAnswers: Int = 0
    var incorrectAnswers: Int = 0
    var skippedCards: Int = 0
    
    var accuracy: Double {
        let answeredCards = correctAnswers + incorrectAnswers
        guard answeredCards > 0 else { return 0.0 }
        return Double(correctAnswers) / Double(answeredCards)
    }
    
    var completionRate: Double {
        let totalCards = totalReviewed + skippedCards
        guard totalCards > 0 else { return 0.0 }
        return Double(totalReviewed) / Double(totalCards)
    }
}


// MARK: - AnyCodable for JSON handling
struct AnyCodable: Codable {
    let value: Any
    
    init(_ value: Any) {
        self.value = value
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        
        if let intValue = try? container.decode(Int.self) {
            value = intValue
        } else if let doubleValue = try? container.decode(Double.self) {
            value = doubleValue
        } else if let stringValue = try? container.decode(String.self) {
            value = stringValue
        } else if let boolValue = try? container.decode(Bool.self) {
            value = boolValue
        } else if let arrayValue = try? container.decode([AnyCodable].self) {
            value = arrayValue.map { $0.value }
        } else if let dictValue = try? container.decode([String: AnyCodable].self) {
            value = dictValue.mapValues { $0.value }
        } else {
            value = NSNull()
        }
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        
        switch value {
        case let intValue as Int:
            try container.encode(intValue)
        case let doubleValue as Double:
            try container.encode(doubleValue)
        case let stringValue as String:
            try container.encode(stringValue)
        case let boolValue as Bool:
            try container.encode(boolValue)
        case let arrayValue as [Any]:
            let anyArray = arrayValue.map { AnyCodable($0) }
            try container.encode(anyArray)
        case let dictValue as [String: Any]:
            let anyDict = dictValue.mapValues { AnyCodable($0) }
            try container.encode(anyDict)
        default:
            try container.encodeNil()
        }
    }
}

// MARK: - Structured Content Models
//struct NoteSection: Identifiable, Codable {
//    let id = UUID()
//    let heading: String
//    let content: String?
//    let subsections: [NoteSection]
//    
//    enum CodingKeys: String, CodingKey {
//        case heading, content, subsections
//    }
//    
//    init(heading: String, content: String? = nil, subsections: [NoteSection] = []) {
//        self.heading = heading
//        self.content = content
//        self.subsections = subsections
//    }
//    
//    init(from decoder: Decoder) throws {
//        let container = try decoder.container(keyedBy: CodingKeys.self)
//        heading = try container.decode(String.self, forKey: .heading)
//        content = try container.decodeIfPresent(String.self, forKey: .content)
//        subsections = try container.decodeIfPresent([NoteSection].self, forKey: .subsections) ?? []
//    }
//}

//struct StructuredNoteContent: Codable {
//    let title: String?
//    let sections: [NoteSection]
//    
//    enum CodingKeys: String, CodingKey {
//        case title, sections
//    }
//    
//    init(title: String? = nil, sections: [NoteSection] = []) {
//        self.title = title
//        self.sections = sections
//    }
//}
//
//// MARK: - Content Parser
//class StructuredContentParser {
//    static func parseStructuredContent(from jsonString: String?) -> StructuredNoteContent? {
//        guard let jsonString = jsonString,
//              let jsonData = jsonString.data(using: .utf8) else {
//            return nil
//        }
//        
//        do {
//            // First, decode as [String: AnyCodable] to handle flexible JSON structure
//            let anyDict = try JSONDecoder().decode([String: AnyCodable].self, from: jsonData)
//            
//            // Convert back to JSON data for structured parsing
//            let reconstructedData = try JSONSerialization.data(withJSONObject: anyDict.mapValues { $0.value })
//            
//            // Parse into our structured model
//            let structuredContent = try JSONDecoder().decode(StructuredNoteContent.self, from: reconstructedData)
//            return structuredContent
//        } catch {
//            print("Failed to parse structured content: \(error)")
//            return nil
//        }
//    }
//    
//    static func toAnyDictionary(_ jsonString: String?) -> [String: Any] {
//        guard let jsonString = jsonString,
//              let jsonData = jsonString.data(using: .utf8),
//              let dict = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else {
//            return [:]
//        }
//        return dict
//    }
//}

// MARK: - Collapsible Section View
struct CollapsibleSectionView: View {
    let section: NoteSection
    let level: Int
    let noteColor: Color
    @State private var isExpanded: Bool
    
    init(section: NoteSection, level: Int = 0, noteColor: Color, defaultExpanded: Bool = true) {
        self.section = section
        self.level = level
        self.noteColor = noteColor
        self._isExpanded = State(initialValue: defaultExpanded || level == 0)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Section Header
            Button(action: {
                withAnimation(.easeInOut(duration: 0.3)) {
                    isExpanded.toggle()
                }
            }) {
                HStack(spacing: 12) {
                    // Indentation based on level
                    HStack(spacing: 0) {
                        ForEach(0..<level, id: \.self) { _ in
                            Rectangle()
                                .fill(noteColor.opacity(0.3))
                                .frame(width: 2, height: 20)
                                .padding(.trailing, 16)
                        }
                    }
                    
                    // Expand/Collapse indicator
                    if !section.subsections.isEmpty {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(noteColor)
                            .animation(.easeInOut(duration: 0.2), value: isExpanded)
                    } else {
                        Circle()
                            .fill(noteColor.opacity(0.6))
                            .frame(width: 6, height: 6)
                    }
                    
                    // Section heading
                    Text(section.heading)
                        .font(.system(
                            size: max(18 - Double(level) * 2, 14),
                            weight: level == 0 ? .bold : (level == 1 ? .semibold : .medium)
                        ))
                        .foregroundColor(level == 0 ? noteColor : AppColors.textColor)
                        .multilineTextAlignment(.leading)
                    
                    Spacer()
                }
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(PlainButtonStyle())
            
            // Section Content & Subsections
            if isExpanded {
                VStack(alignment: .leading, spacing: 12) {
                    // Content
                    if let content = section.content, !content.isEmpty {
                        HStack(spacing: 0) {
                            // Indentation
                            ForEach(0..<(level + 1), id: \.self) { _ in
                                Rectangle()
                                    .fill(Color.clear)
                                    .frame(width: level == 0 ? 0 : 18)
                            }
                            
                            VStack(alignment: .leading, spacing: 8) {
                                Text(parseContent(content))
                                    .font(.system(size: 16))
                                    .foregroundColor(.secondary)
                                    .lineSpacing(4)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.leading, level > 0 ? 12 : 0)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(noteColor.opacity(0.05))
                            )
                        }
                    }
                    
                    // Subsections
                    ForEach(section.subsections) { subsection in
                        CollapsibleSectionView(
                            section: subsection,
                            level: level + 1,
                            noteColor: noteColor,
                            defaultExpanded: false
                        )
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
    
    private func parseContent(_ content: String) -> String {
        // Handle bullet points and formatting
        let lines = content.components(separatedBy: .newlines)
        return lines.map { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("•") || trimmed.hasPrefix("-") || trimmed.hasPrefix("*") {
                return "  " + trimmed
            }
            return trimmed
        }.joined(separator: "\n")
    }
}

// MARK: - Structured Content View
struct StructuredContentView: View {
    let structuredContent: StructuredNoteContent
    let noteColor: Color
    @State private var expandAll = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Header with controls
            HStack {
                Text("Structured Content")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(AppColors.textColor)
                
                Spacer()
                
                Button(action: {
                    expandAll.toggle()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: expandAll ? "minus.square" : "plus.square")
                            .font(.system(size: 14))
                        Text(expandAll ? "Collapse All" : "Expand All")
                            .font(.system(size: 14, weight: .medium))
                    }
                    .foregroundColor(noteColor)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(noteColor.opacity(0.1))
                    .cornerRadius(8)
                }
            }
            
            // Content sections
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    ForEach(structuredContent.sections) { section in
                        CollapsibleSectionView(
                            section: section,
                            level: 0,
                            noteColor: noteColor,
                            defaultExpanded: expandAll
                        )
                        .id("\(section.id)-\(expandAll)") // Force refresh when expandAll changes
                    }
                }
                .padding(.vertical, 8)
            }
        }
        .padding(16)
        .background(Color.white)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 4)
    }
}

// MARK: - Enhanced Note Tab Content
extension NoteDetailView {
    private func enhancedNoteTabContent(note: Note) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            // Summary section
            if let summary = note.summary, !summary.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "doc.text")
                            .font(.system(size: 16))
                            .foregroundColor(AppColors.textColor)
                        
                        Text("Summary")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(AppColors.textColor)
                    }
                    
                    Text(summary)
                        .font(.system(size: 16))
                        .lineSpacing(5)
                        .foregroundColor(.secondary)
                }
                .padding(16)
                .background(Color.white)
                .cornerRadius(16)
                .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
            }
            
            // Structured content or fallback to regular content
            if let structuredContent = parseStructuredContent(from: noteManager.selectedDatabaseNote?.main_structured_content) {
                StructuredContentView(structuredContent: structuredContent, noteColor: AppColors.textColor)
            } else {
                // Fallback to regular content view
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "doc.plaintext")
                            .font(.system(size: 16))
                            .foregroundColor(AppColors.textColor)
                        
                        Text("Content")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(AppColors.textColor)
                    }
                    
                    Text(note.content)
                        .font(.system(size: 16))
                        .lineSpacing(5)
                        .foregroundColor(.secondary)
                }
                .padding(16)
                .background(Color.white)
                .cornerRadius(16)
                .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
            }
        }
    }
    
    private func parseStructuredContent(from jsonString: String?) -> StructuredNoteContent? {
        return StructuredContentParser.parseStructuredContent(from: jsonString)
    }
}

// MARK: - Enhanced DatabaseNote with structured content access
extension DatabaseNote {
    var parsedStructuredContent: StructuredNoteContent? {
        return StructuredContentParser.parseStructuredContent(from: main_structured_content)
    }
}

// MARK: - Updated DatabaseNote for JSONB handling
struct DatabaseNoteWithJsonb: Codable, Identifiable {
    let id: UUID
    let title: String
    let original_text_content: String
    let created_at: String
    let updated_at: String
    var user_id: UUID
    var tags: [String]?
    let note_type: String?
    let icon_name: String?
    let color_hex: String?
    let summary: String?
    let folder_id: UUID?
    // JSONB fields extracted as strings
    let structured_content_title: String?
    let structured_content_json: String? // This will be the full JSON as string
    let simplified_explanation: String?
    let source_url: String?
    let uploaded_file_path: String?
    let created_at_app: String?
    
    enum CodingKeys: String, CodingKey {
        case id, title, original_text_content, created_at, updated_at, user_id, tags, note_type, icon_name, color_hex, summary, folder_id
        case structured_content_title = "structured_title"
        case structured_content_json = "structured_content"
        case simplified_explanation, source_url, uploaded_file_path, created_at_app
    }
    
    // Convert to app Note model
    func toAppNote() -> Note {
        let noteType = Note.NoteType(rawValue: note_type ?? "All") ?? .mixed
        let hex = color_hex ?? AppColors.primaryColor.toHex()
        let icon = icon_name ?? "doc.fill"
        let displayDate = created_at_app ?? formatDate(created_at)
        let srcUrl = source_url ?? "source_url"

        return Note(
            id: id,
            title: title,
            content: original_text_content,
            date: displayDate,
            icon: icon,
            tags: tags ?? [],
            colorHex: hex,
            sourceUrl: srcUrl,
            type: noteType,
            summary: summary
        )
    }
    
    // Convert to DatabaseNote for backward compatibility
    func toDatabaseNote() -> DatabaseNote {
        return DatabaseNote(
            id: id,
            title: title,
            original_text_content: original_text_content,
            created_at: created_at,
            updated_at: updated_at,
            user_id: user_id,
            tags: tags,
            note_type: note_type,
            icon_name: icon_name,
            color_hex: color_hex,
            summary: summary,
            folder_id: folder_id,
            main_structured_content: structured_content_json,
            simplified_explanation: simplified_explanation,
            source_url: source_url,
            uploaded_file_path: uploaded_file_path,
            created_at_app: created_at_app
        )
    }
    
    private func formatDate(_ dateString: String) -> String {
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: dateString) {
            let displayFormatter = DateFormatter()
            displayFormatter.dateStyle = .medium
            return displayFormatter.string(from: date)
        }
        return dateString
    }
}

// MARK: - NoteManager extension to provide access to DatabaseNote
extension NoteManager {
    
    
    func loadNote(id: UUID) {
        isLoading = true
        errorMessage = nil
        
        
        Task {
            do {
                // Query with proper JSONB operators
                let response: [DatabaseNoteWithJsonb] = try await supabase
                    .from("notes")
                    .select("""
                        id,
                        title,
                        original_text_content,
                        created_at,
                        updated_at,
                        user_id,
                        note_type,
                        icon_name,
                        color_hex,
                        summary,
                        folder_id,
                        structured_title: main_structured_content->>title,
                        structured_content: main_structured_content::text,
                        simplified_explanation,
                        source_url,
                        uploaded_file_path,
                        created_at_app
                    """)
                    .eq("id", value: id)
                    .execute()
                    .value
                
                await MainActor.run {
                    if let fetchedNote = response.first {
                        // Convert to DatabaseNote for compatibility
                        let databaseNote = fetchedNote.toDatabaseNote()
                        self.selectedDatabaseNote = databaseNote
                        
                        // Convert to app Note model for UI compatibility
                        self.selectedNote = fetchedNote.toAppNote()
                        
                        print("✅ Successfully loaded note: \(fetchedNote.title)")
                        if let structuredContent = fetchedNote.structured_content_json {
                            print("📊 Structured content available: \(structuredContent.prefix(100))...")
                            
                            // Try to parse the structured content
                            if let parsedContent = StructuredContentParser.parseStructuredContent(from: structuredContent) {
                                print("🎯 Successfully parsed structured content with \(parsedContent.sections.count) sections")
                                if let title = parsedContent.title {
                                    print("📚 Content title: \(title)")
                                }
                            } else {
                                print("⚠️ Failed to parse structured content")
                            }
                        }
                    } else {
                        self.errorMessage = "Note not found"
                        self.selectedNote = nil
                        self.selectedDatabaseNote = nil
                    }
                    
                    self.isLoading = false
                }
                
            } catch {
                await MainActor.run {
                    self.errorMessage = "Failed to load note: \(error.localizedDescription)"
                    self.selectedNote = nil
                    self.selectedDatabaseNote = nil
                    self.isLoading = false
                }
                print("❌ Error loading note: \(error)")
            }
        }
    }
    
    // Helper method to refresh structured content if needed
    func refreshStructuredContent() {
        guard let databaseNote = selectedDatabaseNote else { return }
        
        // Re-parse structured content and update selected note
        let updatedNote = databaseNote.toAppNote()
        self.selectedNote = updatedNote
    }
    
    // Method to check if structured content is available
    var hasStructuredContent: Bool {
        guard let structuredContent = selectedDatabaseNote?.main_structured_content,
              !structuredContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return false
        }
        return StructuredContentParser.parseStructuredContent(from: structuredContent) != nil
    }
}






// MARK: - Simple Section View (No Collapsing)
struct SimpleSectionView: View {
    let section: NoteSection
    let level: Int
    let noteColor: Color
    
    init(section: NoteSection, level: Int = 0, noteColor: Color) {
        self.section = section
        self.level = level
        self.noteColor = noteColor
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Section Header
            HStack(spacing: 12) {
                // Indentation based on level
                if level > 0 {
                    HStack(spacing: 0) {
                        ForEach(0..<level, id: \.self) { _ in
                            Rectangle()
                                .fill(Color.clear)
                                .frame(width: 16)
                        }
                    }
                }
                
                // Simple bullet or indicator
                if level > 0 {
                    Circle()
                        .fill(noteColor.opacity(0.6))
                        .frame(width: 6, height: 6)
                }
                
                // Section heading
                Text(section.heading)
                    .font(.system(
                        size: max(20 - Double(level) * 2, 16),
                        weight: level == 0 ? .bold : (level == 1 ? .semibold : .medium)
                    ))
                    .foregroundColor(level == 0 ? noteColor : AppColors.textColor)
                    .multilineTextAlignment(.leading)
                
                Spacer()
            }
            .padding(.vertical, level == 0 ? 8 : 4)
            
            // Section Content
            if let content = section.content, !content.isEmpty {
                HStack(spacing: 0) {
                    // Indentation for content
                    if level > 0 {
                        ForEach(0..<(level + 1), id: \.self) { _ in
                            Rectangle()
                                .fill(Color.clear)
                                .frame(width: 16)
                        }
                    }
                    
                    Text(parseContent(content))
                        .font(.system(size: 16))
                        .foregroundColor(.secondary)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, level > 0 ? 8 : 0)
                }
                .padding(.bottom, 8)
            }
            
            // Subsections (Always shown)
            ForEach(section.subsections) { subsection in
                SimpleSectionView(
                    section: subsection,
                    level: level + 1,
                    noteColor: noteColor
                )
                .padding(.leading, level == 0 ? 0 : 8)
            }
        }
    }
    
    private func parseContent(_ content: String) -> String {
        // Handle bullet points and formatting
        let lines = content.components(separatedBy: .newlines)
        return lines.map { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("•") || trimmed.hasPrefix("-") || trimmed.hasPrefix("*") {
                return "  " + trimmed
            }
            return trimmed
        }.joined(separator: "\n")
    }
}

// MARK: - Simple Structured Content View (No Collapse Controls)
struct SimpleStructuredContentView: View {
    let structuredContent: StructuredNoteContent
    let noteColor: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Simple header without controls
            HStack {
                Image(systemName: "doc.richtext")
                    .font(.system(size: 18))
                    .foregroundColor(noteColor)
                
                Text("Content")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(AppColors.textColor)
            }
            .padding(.bottom, 8)
            
            // All content sections (always expanded)
            VStack(alignment: .leading, spacing: 20) {
                ForEach(structuredContent.sections) { section in
                    SimpleSectionView(
                        section: section,
                        level: 0,
                        noteColor: noteColor
                    )
                }
            }
        }
        .padding(16)
        .background(Color.white)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 4)
    }
}

// MARK: - Enhanced Rich Text Section View
struct RichTextSectionView: View {
    let section: NoteSection
    let level: Int
    let noteColor: Color
    
    init(section: NoteSection, level: Int = 0, noteColor: Color) {
        self.section = section
        self.level = level
        self.noteColor = noteColor
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Heading with proper styling
            if !section.heading.isEmpty {
                headingView
            }
            
            // Content with rich formatting
            if let content = section.content, !content.isEmpty {
                contentView(content)
            }
            
            // Subsections with proper spacing
            if !section.subsections.isEmpty {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(section.subsections) { subsection in
                        RichTextSectionView(
                            section: subsection,
                            level: level + 1,
                            noteColor: noteColor
                        )
                    }
                }
                .padding(.top, 8)
            }
        }
    }
    
    @ViewBuilder
    private var headingView: some View {
        HStack(alignment: .top, spacing: 8) {
            // Left border for nested sections
            if level > 0 {
                Rectangle()
                    .fill(noteColor.opacity(0.3))
                    .frame(width: 3)
                    .cornerRadius(1.5)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text(section.heading)
                    .font(headingFont)
                    .fontWeight(headingWeight)
                    .foregroundColor(headingColor)
                    .multilineTextAlignment(.leading)
                
                // Subtle underline for main headings
                if level == 0 {
                    Rectangle()
                        .fill(noteColor.opacity(0.2))
                        .frame(height: 1)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.bottom, level == 0 ? 12 : 6)
    }
    
    private func contentView(_ content: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            // Consistent left spacing for nested content
            if level > 0 {
                Rectangle()
                    .fill(Color.clear)
                    .frame(width: 3)
            }
            
            VStack(alignment: .leading, spacing: 8) {
                Text(formatContent(content))
                    .font(.system(size: contentFontSize))
                    .foregroundColor(.secondary)
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, level > 0 ? 12 : 0)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(level > 0 ? noteColor.opacity(0.03) : Color.clear)
            )
        }
        .padding(.bottom, 8)
    }
    
    // MARK: - Computed Properties for Styling
    
    private var headingFont: Font {
        switch level {
        case 0: return .system(size: 22, weight: .bold, design: .default)
        case 1: return .system(size: 20, weight: .semibold, design: .default)
        case 2: return .system(size: 18, weight: .medium, design: .default)
        default: return .system(size: 16, weight: .medium, design: .default)
        }
    }
    
    private var headingWeight: Font.Weight {
        switch level {
        case 0: return .bold
        case 1: return .semibold
        default: return .medium
        }
    }
    
    private var headingColor: Color {
        switch level {
        case 0: return noteColor
        case 1: return AppColors.textColor
        default: return AppColors.textColor.opacity(0.8)
        }
    }
    
    private var contentFontSize: CGFloat {
        return max(16 - CGFloat(level) * 0.5, 14)
    }
    
    private func formatContent(_ content: String) -> String {
        let lines = content.components(separatedBy: .newlines)
        return lines.map { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            
            // Handle different bullet point styles
            if trimmed.hasPrefix("•") || trimmed.hasPrefix("◦") {
                return "  " + trimmed
            } else if trimmed.hasPrefix("-") || trimmed.hasPrefix("*") {
                return "  • " + String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces)
            } else if trimmed.hasPrefix("1.") || trimmed.hasPrefix("2.") || trimmed.hasPrefix("3.") {
                return "  " + trimmed
            }
            
            return trimmed
        }
        .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        .joined(separator: "\n")
    }
}

// MARK: - Final Rich Text Content View
struct RichTextContentView: View {
    let structuredContent: StructuredNoteContent
    let noteColor: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Clean header
            HStack(spacing: 12) {
                Image(systemName: "doc.richtext")
                    .font(.system(size: 18))
                    .foregroundColor(noteColor)
                
                Text("Content")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(AppColors.textColor)
            }
            
            // Rich text content (all expanded)
            VStack(alignment: .leading, spacing: 24) {
                ForEach(structuredContent.sections) { section in
                    RichTextSectionView(
                        section: section,
                        level: 0,
                        noteColor: noteColor
                    )
                    
                    // Add separator between main sections
                    if section.id != structuredContent.sections.last?.id {
                        Divider()
                            .background(noteColor.opacity(0.1))
                            .padding(.vertical, 8)
                    }
                }
            }
        }
        .padding(16)
        .background(Color.white)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 4)
    }
}

// MARK: - Enhanced Note Tab Content Extension Update
extension NoteDetailView {
    private func enhancedNoteTabContentSimplified(note: Note) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            // Summary section
            if let summary = note.summary, !summary.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "doc.text")
                            .font(.system(size: 16))
                            .foregroundColor(AppColors.textColor)
                        
                        Text("Summary")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(AppColors.textColor)
                    }
                    
                    Text(summary)
                        .font(.system(size: 16))
                        .lineSpacing(5)
                        .foregroundColor(.secondary)
                }
                .padding(16)
                .background(Color.white)
                .cornerRadius(16)
                .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
            }
            
            // Use the new rich text content view instead of collapsible
            if let structuredContent = parseStructuredContent(from: noteManager.selectedDatabaseNote?.main_structured_content) {
                FinalEnhancedContentView(
                    structuredContent: structuredContent,
                    noteColor: AppColors.primaryColor
                )
            } else {
                // Fallback to regular content view
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "doc.plaintext")
                            .font(.system(size: 16))
                            .foregroundColor(AppColors.textColor)
                        
                        Text("Content")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(AppColors.textColor)
                    }
                    
                    Text(note.content)
                        .font(.system(size: 16))
                        .lineSpacing(5)
                        .foregroundColor(.secondary)
                }
                .padding(16)
                .background(Color.white)
                .cornerRadius(16)
                .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
            }
        }
    }
}


// MARK: - Fixed Structured Content Models
struct NoteSection: Identifiable, Codable {
    let id = UUID()
    let heading: String
    let content: String?
    let subsections: [NoteSection]
    
    enum CodingKeys: String, CodingKey {
        case heading, content, subsections
    }
    
    init(heading: String, content: String? = nil, subsections: [NoteSection] = []) {
        self.heading = heading
        self.content = content
        self.subsections = subsections
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        heading = try container.decode(String.self, forKey: .heading)
        content = try container.decodeIfPresent(String.self, forKey: .content)
        subsections = try container.decodeIfPresent([NoteSection].self, forKey: .subsections) ?? []
    }
}

struct StructuredNoteContent: Codable {
    let title: String?
    let sections: [NoteSection]
    
    enum CodingKeys: String, CodingKey {
        case title, sections
    }
    
    init(title: String? = nil, sections: [NoteSection] = []) {
        self.title = title
        self.sections = sections
    }
}

// MARK: - Enhanced Content Parser
class StructuredContentParser {
    static func parseStructuredContent(from jsonString: String?) -> StructuredNoteContent? {
        guard let jsonString = jsonString,
              !jsonString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let jsonData = jsonString.data(using: .utf8) else {
            print("❌ Invalid JSON string")
            return nil
        }
        
        do {
            let decoder = JSONDecoder()
            let structuredContent = try decoder.decode(StructuredNoteContent.self, from: jsonData)
            
            print("✅ Successfully parsed structured content:")
            print("   Title: \(structuredContent.title ?? "No title")")
            print("   Sections: \(structuredContent.sections.count)")
            
            // Debug section structure
            for (index, section) in structuredContent.sections.enumerated() {
                print("   Section \(index + 1): \(section.heading)")
                print("     Content: \(section.content?.prefix(50) ?? "No content")...")
                print("     Subsections: \(section.subsections.count)")
            }
            
            return structuredContent
            
        } catch {
            print("❌ Failed to parse structured content: \(error)")
            
            // Debug: Try to parse as any dictionary first
            if let jsonObject = try? JSONSerialization.jsonObject(with: jsonData, options: []) {
                print("🔍 JSON is valid, structure issue:")
                print(jsonObject)
            } else {
                print("🔍 Invalid JSON format")
            }
            
            return nil
        }
    }
    
    static func toAnyDictionary(_ jsonString: String?) -> [String: Any] {
        guard let jsonString = jsonString,
              let jsonData = jsonString.data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else {
            return [:]
        }
        return dict
    }
}

// MARK: - Enhanced Rich Text Section View with Better Styling
struct EnhancedRichTextSectionView: View {
    let section: NoteSection
    let level: Int
    let noteColor: Color
    
    init(section: NoteSection, level: Int = 0, noteColor: Color) {
        self.section = section
        self.level = level
        self.noteColor = noteColor
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Section heading with improved styling
            if !section.heading.isEmpty {
                headingView
            }
            
            // Section content with better formatting
            if let content = section.content, !content.isEmpty {
                contentView(content)
            }
            
            // Subsections with proper indentation
            if !section.subsections.isEmpty {
                VStack(alignment: .leading, spacing: level == 0 ? 20 : 16) {
                    ForEach(section.subsections) { subsection in
                        EnhancedRichTextSectionView(
                            section: subsection,
                            level: level + 1,
                            noteColor: noteColor
                        )
                    }
                }
                .padding(.leading, level > 0 ? 16 : 0)
                .padding(.top, 8)
            }
        }
    }
    
    @ViewBuilder
    private var headingView: some View {
        HStack(alignment: .top, spacing: 12) {
            // Visual hierarchy indicators
            if level > 0 {
                VStack(spacing: 0) {
                    Circle()
                        .fill(noteColor.opacity(levelOpacity))
                        .frame(width: circleSize, height: circleSize)
                    
                    if !section.subsections.isEmpty {
                        Rectangle()
                            .fill(noteColor.opacity(0.2))
                            .frame(width: 2, height: 20)
                    }
                }
            }
            
            VStack(alignment: .leading, spacing: 6) {
                Text(section.heading)
                    .font(headingFont)
                    .fontWeight(headingWeight)
                    .foregroundColor(headingColor)
                    .multilineTextAlignment(.leading)
                
                // Decorative underline for main sections
                if level == 0 {
                    HStack {
                        Rectangle()
                            .fill(
                                LinearGradient(
                                    colors: [noteColor.opacity(0.6), noteColor.opacity(0.1)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(height: 2)
                            .cornerRadius(1)
                        
                        Spacer()
                    }
                }
            }
        }
        .padding(.bottom, level == 0 ? 16 : 8)
    }
    
    private func contentView(_ content: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            // Consistent spacing alignment
            if level > 0 {
                Rectangle()
                    .fill(Color.clear)
                    .frame(width: circleSize)
            }
            
            VStack(alignment: .leading, spacing: 8) {
                Text(formatContent(content))
                    .font(.system(size: contentFontSize, weight: .regular))
                    .foregroundColor(contentColor)
                    .lineSpacing(6)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .background(contentBackground)
        }
        .padding(.bottom, 12)
    }
    
    // MARK: - Dynamic Styling Properties
    
    private var levelOpacity: Double {
        max(0.8 - Double(level) * 0.15, 0.3)
    }
    
    private var circleSize: CGFloat {
        max(8 - CGFloat(level) * 1, 4)
    }
    
    private var headingFont: Font {
        switch level {
        case 0: return .system(size: 24, weight: .bold, design: .default)
        case 1: return .system(size: 20, weight: .semibold, design: .default)
        case 2: return .system(size: 18, weight: .medium, design: .default)
        default: return .system(size: 16, weight: .medium, design: .default)
        }
    }
    
    private var headingWeight: Font.Weight {
        switch level {
        case 0: return .bold
        case 1: return .semibold
        default: return .medium
        }
    }
    
    private var headingColor: Color {
        switch level {
        case 0: return noteColor
        case 1: return AppColors.textColor
        default: return AppColors.textColor.opacity(0.85)
        }
    }
    
    private var contentFontSize: CGFloat {
        max(16 - CGFloat(level) * 0.5, 14)
    }
    
    private var contentColor: Color {
        .secondary.opacity(max(1.0 - Double(level) * 0.1, 0.7))
    }
    
    private var horizontalPadding: CGFloat {
        level > 0 ? 12 : 0
    }
    
    private var verticalPadding: CGFloat {
        level > 0 ? 12 : 8
    }
    
    @ViewBuilder
    private var contentBackground: some View {
        if level > 0 {
            RoundedRectangle(cornerRadius: 8)
                .fill(noteColor.opacity(0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(noteColor.opacity(0.1), lineWidth: 0.5)
                )
        } else {
            Color.clear
        }
    }
    
    private func formatContent(_ content: String) -> String {
        let lines = content.components(separatedBy: .newlines)
        return lines.compactMap { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { return nil }
            
            // Enhanced bullet point handling
            if trimmed.hasPrefix("•") || trimmed.hasPrefix("◦") {
                return "  " + trimmed
            } else if trimmed.hasPrefix("-") || trimmed.hasPrefix("*") {
                return "  • " + String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces)
            } else if trimmed.range(of: #"^\d+\."#, options: .regularExpression) != nil {
                return "  " + trimmed
            }
            
            return trimmed
        }
        .joined(separator: "\n")
    }
}

// MARK: - Final Enhanced Content View
struct FinalEnhancedContentView: View {
    let structuredContent: StructuredNoteContent
    let noteColor: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            // Elegant header with title support
            headerView
            
            // Content sections
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 28) {
                    ForEach(Array(structuredContent.sections.enumerated()), id: \.element.id) { index, section in
                        VStack(alignment: .leading, spacing: 0) {
                            EnhancedRichTextSectionView(
                                section: section,
                                level: 0,
                                noteColor: noteColor
                            )
                            
                            // Elegant separator between sections (except last)
                            if index < structuredContent.sections.count - 1 {
                                HStack {
                                    Rectangle()
                                        .fill(
                                            LinearGradient(
                                                colors: [
                                                    Color.clear,
                                                    noteColor.opacity(0.2),
                                                    Color.clear
                                                ],
                                                startPoint: .leading,
                                                endPoint: .trailing
                                            )
                                        )
                                        .frame(height: 1)
                                }
                                .padding(.vertical, 20)
                            }
                        }
                    }
                }
                .padding(.vertical, 8)
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.06), radius: 12, x: 0, y: 4)
        )
    }
    
    @ViewBuilder
    private var headerView: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Main header
            HStack(spacing: 12) {
                Image(systemName: "doc.richtext")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(AppColors.textColor)
                
                Text("Content")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(AppColors.textColor)
            }
            
            // Content title if available
            if let title = structuredContent.title, !title.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(title)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(noteColor)
                    
                    Rectangle()
                        .fill(noteColor.opacity(0.3))
                        .frame(height: 2)
                        .cornerRadius(1)
                }
            }
        }
        .padding(.bottom, 8)
    }
}

// MARK: - Updated Extension for NoteDetailView
extension NoteDetailView {
    func finalEnhancedNoteTabContent(note: Note) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            // Summary section (unchanged)
            if let summary = note.summary, !summary.isEmpty {
                summarySection(summary: summary)
            }
            
            // Enhanced structured content or fallback
            if let structuredContent = parseStructuredContent(from: noteManager.selectedDatabaseNote?.main_structured_content) {
                FinalEnhancedContentView(
                    structuredContent: structuredContent,
                    noteColor: Color(hex: note.colorHex) ?? AppColors.primaryColor
                )
            } else {
                fallbackContentView(note: note)
            }
        }
    }
    
    private func summarySection(summary: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "doc.text")
                    .font(.system(size: 16))
                    .foregroundColor(AppColors.textColor)
                
                Text("Summary")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(AppColors.textColor)
            }
            
            Text(summary)
                .font(.system(size: 16))
                .lineSpacing(5)
                .foregroundColor(.secondary)
        }
        .padding(16)
        .background(Color.white)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
    }
    
    private func fallbackContentView(note: Note) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "doc.plaintext")
                    .font(.system(size: 16))
                    .foregroundColor(AppColors.textColor)
                
                Text("Content")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(AppColors.textColor)
            }
            
            Text(note.content)
                .font(.system(size: 16))
                .lineSpacing(5)
                .foregroundColor(.secondary)
        }
        .padding(16)
        .background(Color.white)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
    }
}


