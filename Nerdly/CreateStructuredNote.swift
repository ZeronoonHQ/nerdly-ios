//
//  NoteProcessingView.swift
//  Nerdly
//
//  AI-powered note processing using the Feynman Technique
//

import SwiftUI
import Foundation

// MARK: - Note Processing Models
struct NoteProcessingRequest {
    var title: String? = ""
    var originalContent: String? = nil
    var noteType: NoteType
    var tags: [String]? = []
    var iconName: String? = ""
    var colorHex: String? = ""
    var sourceUrl: String? = ""
    var transcriptData: DeepgramResponse? = nil
    var folderId: UUID? = nil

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
}


struct ProcessedNoteContent: Codable {
    let summary: String
    let simplifiedExplanation: String
    let mainStructuredContent: StructuredContent
}

// Updated to match the AI response structure
struct StructuredContent: Codable {
    let title: String
    let sections: [ContentSection]
}

struct ContentSection: Codable {
    let heading: String
    let content: String?
    let subsections: [ContentSection]
    
    // Custom initializer with defaults
    init(heading: String, content: String? = nil, subsections: [ContentSection] = []) {
        self.heading = heading
        self.content = content
        self.subsections = subsections
    }
    
    // Custom decoder to handle missing subsections
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        heading = try container.decode(String.self, forKey: .heading)
        content = try container.decodeIfPresent(String.self, forKey: .content)
        subsections = try container.decodeIfPresent([ContentSection].self, forKey: .subsections) ?? []
    }
    
    // Custom encoder to ensure subsections is always present
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        
        try container.encode(heading, forKey: .heading)
        try container.encodeIfPresent(content, forKey: .content)
        try container.encode(subsections, forKey: .subsections)
    }
    
    enum CodingKeys: String, CodingKey {
        case heading
        case content
        case subsections
    }
}

// MARK: - Legacy Models (for backward compatibility if needed)
struct LegacyStructuredContent: Codable {
    let keyPoints: [KeyPoint]
    let concepts: [Concept]
    let examples: [Example]
    let connections: [Connection]
    let feynmanExplanation: String
    let difficulty: String
    let estimatedReadTime: Int
}

struct KeyPoint: Codable {
    let id: String
    let title: String
    let description: String
    let importance: String
}

struct Concept: Codable {
    let id: String
    let name: String
    let definition: String
    let simpleExplanation: String
    let relatedConcepts: [String]
}

struct Example: Codable {
    let id: String
    let title: String
    let description: String
    let relatedConcept: String
}

struct Connection: Codable {
    let id: String
    let fromConcept: String
    let toConcept: String
    let relationship: String
}

// MARK: - Helper Extensions
extension StructuredContent {
    // Helper computed properties to extract information for UI display
    var totalSections: Int {
        return sections.count + sections.reduce(0) { total, section in
            total + section.totalSubsections
        }
    }
    
    var estimatedReadTime: Int {
        let wordsPerMinute = 200
        let totalWords = sections.reduce(0) { total, section in
            total + section.wordCount
        }
        return max(1, totalWords / wordsPerMinute)
    }
    
    var difficulty: String {
        // Simple heuristic based on depth and complexity
        let maxDepth = sections.reduce(0) { maxDepth, section in
            max(maxDepth, section.maxDepth)
        }
        
        switch maxDepth {
        case 0...1: return "beginner"
        case 2...3: return "intermediate"
        default: return "advanced"
        }
    }
}

extension ContentSection {
    var totalSubsections: Int {
        return subsections.count + subsections.reduce(0) { total, subsection in
            total + subsection.totalSubsections
        }
    }
    
    var wordCount: Int {
        let contentWords = content?.split(separator: " ").count ?? 0
        let subsectionWords = subsections.reduce(0) { total, subsection in
            total + subsection.wordCount
        }
        return contentWords + subsectionWords
    }
    
    var maxDepth: Int {
        if subsections.isEmpty {
            return 0
        }
        return 1 + subsections.reduce(0) { maxDepth, subsection in
            max(maxDepth, subsection.maxDepth)
        }
    }
}

// MARK: - AI Processing Service
class ProcessedNoteService: ObservableObject {
    private let supabase = SupabaseManager.shared.client
    
    
    
   
    
    private func saveTags(_ tagNames: [String], for noteId: UUID, userId: UUID) async throws {
        guard !tagNames.isEmpty else { return }
        
        for tagName in tagNames {
            let trimmedTag = tagName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedTag.isEmpty else { continue }
            
            // Try to find existing tag
            let existingTags: [Tag] = try await supabase
                .from("tags")
                .select()
                .eq("name", value: trimmedTag)
                .eq("user_id", value: userId.uuidString)
                .execute()
                .value
            
            let tagId: UUID
            if let existingTag = existingTags.first {
                tagId = existingTag.id
            } else {
                // Create new tag
                let tagPayload = NewTag(
                    user_id: userId.uuidString,
                    name: trimmedTag,
                    color_hex: "#333333"
                )
                
                let newTags: [Tag] = try await supabase
                    .from("tags")
                    .insert(tagPayload)
                    .select()
                    .execute()
                    .value
                
                guard let newTag = newTags.first else {
                    continue
                }
                tagId = newTag.id
            }
            
            // Link tag to note
            let noteTagPayload = NoteTagLink(
                note_id: noteId.uuidString,
                tag_id: tagId.uuidString
            )
            
            try await supabase
                .from("note_tags")
                .insert(noteTagPayload)
                .execute()
        }
    }
    
    private func saveTranscriptEntries(_ transcriptData: DeepgramResponse, for noteId: UUID) async throws {
        guard let channel = transcriptData.results.channels.first,
              let alternative = channel.alternatives.first else {
            return
        }
        
        var entries: [TranscriptEntryInsert] = []
        
        // Word-level entries (the current server sends sentences only)
        if let words = alternative.words {
            for (index, word) in words.enumerated() {
                entries.append(TranscriptEntryInsert(
                    note_id: noteId,
                    timestamp_text: formatTimestamp(word.start),
                    timestamp_seconds: word.start,
                    text_content: word.punctuated_word ?? word.word,
                    entry_order: index
                ))
            }
        }
        
        // Paragraph-level entries
        if let paragraphs = alternative.paragraphs?.paragraphs {
            for (paragraphIndex, paragraph) in paragraphs.enumerated() {
                for (sentenceIndex, sentence) in paragraph.sentences.enumerated() {
                    entries.append(TranscriptEntryInsert(
                        note_id: noteId,
                        timestamp_text: formatTimestamp(sentence.start),
                        timestamp_seconds: sentence.start,
                        text_content: sentence.text,
                        entry_order: (paragraphIndex * 1000) + sentenceIndex
                    ))
                }
            }
        }
        
        // one request for all rows (it used to be one request per word)
        guard !entries.isEmpty else { return }
        try await supabase
            .from("transcript_entries")
            .insert(entries)
            .execute()
    }
    
    private func formatTimestamp(_ seconds: Double) -> String {
        let totalSeconds = Int(seconds)
        let minutes = totalSeconds / 60
        let remainingSeconds = totalSeconds % 60
        return String(format: "%02d:%02d", minutes, remainingSeconds)
    }
}


// MARK: - Processing View
struct NoteProcessingView: View {
    let request: NoteProcessingRequest
    let userId: UUID
    let onComplete: (UUID) -> Void
    let onCancel: () -> Void
    
    @StateObject private var aiProcessor = NoteAIProcessor()
    @StateObject private var noteService = ProcessedNoteService()
    
    @State private var processingStage: ProcessingStage = .initializing
    @State private var progress: Double = 0.0
    @State private var errorMessage: String?
    @State private var showingError = false
    @State private var processedContent: ProcessedNoteContent?
    @State private var savedNoteId: UUID?
    
    enum ProcessingStage: CaseIterable {
        case initializing
        case analyzingContent
        case generatingStructure
        case creatingExplanation
        case savingToDatabase
        case completed
        case failed
    }
    
    var body: some View {
        VStack(spacing: 0) {
            headerView
            
            ScrollView {
                VStack(spacing: 32) {
                    titleSection
                    processingSection
                    contentPreview
                    completeButton
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 32)
            }
        }
        .background(AppColors.thirdColor)
        .onAppear {
            startProcessing()
        }
        .alert("Processing Error", isPresented: $showingError) {
            Button("Retry") {
                startProcessing()
            }
            Button("Cancel") {
                onCancel()
            }
        } message: {
            Text(errorMessage ?? "An unknown error occurred")
        }
    }
    
    // MARK: - Header View
    private var headerView: some View {
        HStack {
            Button("Cancel") {
                onCancel()
            }
            .foregroundColor(AppColors.primaryColor)
            .disabled(processingStage == .savingToDatabase)
            
            Spacer()
            
            Text("Processing Note")
                .font(.system(size: 18, weight: .semibold))
            
            Spacer()
            
            // Empty space to balance the header
            Button("") { }
                .opacity(0)
                .disabled(true)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(Color.white)
    }
    
    // MARK: - Title Section
    private var titleSection: some View {
        VStack(spacing: 12) {
            Text(request.title ?? "")
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(AppColors.textColor)
                .multilineTextAlignment(.center)
            
            noteTypeView
            tagsView
        }
    }
    
    private var noteTypeView: some View {
        HStack {
            Image(systemName: request.iconName ?? "doc.text")
                .foregroundColor(Color(hex: request.colorHex ?? "#007AFF"))
            Text(request.noteType.rawValue.capitalized)
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.secondary)
        }
    }
    
    @ViewBuilder
    private var tagsView: some View {
        if !(request.tags?.isEmpty ?? true) {
            Text("Tags: \(request.tags?.joined(separator: ", "))")
                .font(.system(size: 14))
                .foregroundColor(.secondary)
        }
    }
    
    // MARK: - Processing Section
    private var processingSection: some View {
        VStack(spacing: 24) {
            progressCircle
            stageDescription
            stageIndicators
        }
    }
    
    private var progressCircle: some View {
        ZStack {
            Circle()
                .stroke(AppColors.lightGray, lineWidth: 8)
                .frame(width: 120, height: 120)
            
            Circle()
                .trim(from: 0, to: progress)
                .stroke(AppColors.primaryColor, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .frame(width: 120, height: 120)
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.5), value: progress)
            
            progressIndicator
        }
    }
    
    @ViewBuilder
    private var progressIndicator: some View {
        VStack {
            if processingStage == .completed {
                Image(systemName: "checkmark")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundColor(AppColors.primaryColor)
            } else if processingStage == .failed {
                Image(systemName: "xmark")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundColor(.red)
            } else {
                Text("\(Int(progress * 100))%")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(AppColors.primaryColor)
            }
        }
    }
    
    private var stageDescription: some View {
        VStack(spacing: 8) {
            Text(stageTitle)
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(AppColors.textColor)
            
            Text(stageDescriptionText)
                .font(.system(size: 16))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
    }
    
    private var stageIndicators: some View {
        VStack(spacing: 16) {
            ForEach(ProcessingStage.allCases, id: \.self) { stage in
                stageIndicatorRow(for: stage)
            }
        }
    }
    
    private func stageIndicatorRow(for stage: ProcessingStage) -> some View {
        HStack {
            Image(systemName: stageIcon(for: stage))
                .foregroundColor(stageColor(for: stage))
                .frame(width: 20)
            
            Text(stageName(for: stage))
                .font(.system(size: 16))
                .foregroundColor(stageColor(for: stage))
            
            Spacer()
            
            stageTrailingIcon(for: stage)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(isStageActive(stage) ? AppColors.lightGray : Color.clear)
        )
    }
    
    @ViewBuilder
    private func stageTrailingIcon(for stage: ProcessingStage) -> some View {
        if isStageCompleted(stage) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundColor(.green)
        } else if processingStage == stage {
            ProgressView()
                .scaleEffect(0.8)
        }
    }
    

    
    
    // MARK: - Complete Button
    @ViewBuilder
    private var completeButton: some View {
        if processingStage == .completed, let noteId = savedNoteId {
            Button(action: {
                onComplete(noteId)
            }) {
                Text("View Note")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(AppColors.primaryColor)
                    .cornerRadius(12)
            }
            .padding(.horizontal, 24)
        }
    }
    
    // MARK: - Processing Logic
    private func startProcessing() {
        Task {
            await processNote()
        }
    }
    
    @MainActor
    private func processNote() async {
        do {
            // Stage 1: Initialize
            processingStage = .initializing
            progress = 0.1
            try await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds
            
            // Stage 2: Analyze Content
            processingStage = .analyzingContent
            progress = 0.3
            try await Task.sleep(nanoseconds: 1_000_000_000) // 1 second
            
            // Stage 3: Generate Structure
            processingStage = .generatingStructure
            progress = 0.5
            
            let processed = try await aiProcessor.processNote(request)
            processedContent = processed
            
            // Stage 4: Create Explanation
            processingStage = .creatingExplanation
            progress = 0.7
            try await Task.sleep(nanoseconds: 1_000_000_000) // 1 second
            
            // Stage 5: Save to Database
            processingStage = .savingToDatabase
            progress = 0.9
            
            let noteId = try await noteService.saveProcessedNote(processed, from: request, userId: userId)
            savedNoteId = noteId
            
            // Stage 6: Complete
            processingStage = .completed
            progress = 1.0
            
        } catch {
            processingStage = .failed
            errorMessage = error.localizedDescription
            showingError = true
        }
    }
    
    // MARK: - Helper Properties and Methods
    private var stageTitle: String {
        switch processingStage {
        case .initializing: return "Initializing"
        case .analyzingContent: return "Analyzing Content"
        case .generatingStructure: return "Generating Structure"
        case .creatingExplanation: return "Creating Explanation"
        case .savingToDatabase: return "Saving Note"
        case .completed: return "Complete!"
        case .failed: return "Processing Failed"
        }
    }
    
    private var stageDescriptionText: String {
        switch processingStage {
        case .initializing: return "Preparing your content for processing..."
        case .analyzingContent: return "Understanding the key concepts and topics..."
        case .generatingStructure: return "Creating structured learning materials..."
        case .creatingExplanation: return "Simplifying complex ideas using the Feynman Technique..."
        case .savingToDatabase: return "Saving your processed note..."
        case .completed: return "Your note has been processed and is ready to view!"
        case .failed: return "Something went wrong during processing."
        }
    }
    
    private func stageIcon(for stage: ProcessingStage) -> String {
        switch stage {
        case .initializing: return "gear"
        case .analyzingContent: return "magnifyingglass"
        case .generatingStructure: return "square.grid.2x2"
        case .creatingExplanation: return "lightbulb"
        case .savingToDatabase: return "square.and.arrow.down"
        case .completed: return "checkmark.circle"
        case .failed: return "xmark.circle"
        }
    }
    
    private func stageColor(for stage: ProcessingStage) -> Color {
        if isStageCompleted(stage) {
            return .green
        } else if processingStage == stage {
            return AppColors.primaryColor
        } else if stage == .failed {
            return .red
        } else {
            return .secondary
        }
    }
    
    private func stageName(for stage: ProcessingStage) -> String {
        switch stage {
        case .initializing: return "Initialize"
        case .analyzingContent: return "Analyze Content"
        case .generatingStructure: return "Generate Structure"
        case .creatingExplanation: return "Create Explanation"
        case .savingToDatabase: return "Save to Cloud"
        case .completed: return "Complete"
        case .failed: return "Failed"
        }
    }
    
    private func isStageCompleted(_ stage: ProcessingStage) -> Bool {
        let stages: [ProcessingStage] = [.initializing, .analyzingContent, .generatingStructure, .creatingExplanation, .savingToDatabase, .completed]
        guard let currentIndex = stages.firstIndex(of: processingStage),
              let stageIndex = stages.firstIndex(of: stage) else {
            return false
        }
        return stageIndex < currentIndex || processingStage == .completed
    }
    
    private func isStageActive(_ stage: ProcessingStage) -> Bool {
        return processingStage == stage
    }
}

// MARK: - Supporting Models and Extensions
//extension ProcessingStage: CaseIterable {
//    static var allCases: [ProcessingStage] {
//        return [.initializing, .analyzingContent, .generatingStructure, .creatingExplanation, .savingToDatabase]
//    }
//}

struct OpenAIRequest: Codable {
    let model: String
    let messages: [OpenAIMessage]
    let temperature: Double
    let maxTokens: Int
    
    enum CodingKeys: String, CodingKey {
        case model, messages, temperature
        case maxTokens = "max_tokens"
    }
}

struct OpenAIMessage: Codable {
    let role: String
    let content: String
}

struct OpenAIResponse: Codable {
    let choices: [OpenAIChoice]
}

struct OpenAIChoice: Codable {
    let message: OpenAIMessage
}

struct Tag: Codable {
    let id: UUID
    let name: String
    let userId: UUID?
    let colorHex: String?
    
    enum CodingKeys: String, CodingKey {
        case id, name
        case userId = "user_id"
        case colorHex = "color_hex"
    }
}


struct DeepgramWord: Codable {
    let word: String
    let start: Double
    let end: Double
    let confidence: Double
    let punctuated_word: String?
}

struct DeepgramParagraphs: Codable {
    let transcript: String
    let paragraphs: [DeepgramParagraph]
}

struct DeepgramParagraph: Codable {
    let sentences: [DeepgramSentence]
    let num_words: Int
    let start: Double
    let end: Double
}

struct DeepgramSentence: Codable {
    let text: String
    let start: Double
    let end: Double
}

enum ProcessingError: LocalizedError {
    case apiError(String)
    case noContent
    case invalidJSON
    case databaseError(String)
    
    var errorDescription: String? {
        switch self {
        case .apiError(let message): return message
        case .noContent: return "No content received from AI"
        case .invalidJSON: return "Invalid response format"
        case .databaseError(let message): return message
        }
    }
}


struct NewTag: Encodable {
    let user_id: String
    let name: String
    let color_hex: String
}

struct NoteTagLink: Encodable {
    let note_id: String
    let tag_id: String
}


// MARK: - Updated Content Preview Section
extension NoteProcessingView {
    
    @ViewBuilder
    var contentPreview: some View {
        if let content = processedContent {
            VStack(alignment: .leading, spacing: 16) {
                Text("Preview")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(AppColors.textColor)
                
                summaryPreview(content: content)
                structurePreview(content: content)
                statsPreview(content: content)
            }
            .padding(20)
            .background(Color.white)
            .cornerRadius(12)
        }
    }
    
    
    private func summaryPreview(content: ProcessedNoteContent) -> some View {
            VStack(alignment: .leading, spacing: 12) {
                Text("Summary")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(AppColors.textColor)
                
                Text(content.summary)
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
                    .padding(12)
                    .background(AppColors.lightGray)
                    .cornerRadius(8)
            }
        }
        
        private func structurePreview(content: ProcessedNoteContent) -> some View {
            VStack(alignment: .leading, spacing: 12) {
                Text("Structure")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(AppColors.textColor)
                
                structureContentView(content: content)
            }
        }
        
        private func structureContentView(content: ProcessedNoteContent) -> some View {
            VStack(alignment: .leading, spacing: 8) {
                structureTitleView(content: content)
                sectionListView(content: content)
                remainingSectionsView(content: content)
            }
            .padding(12)
            .background(AppColors.lightGray)
            .cornerRadius(8)
        }
        
        private func structureTitleView(content: ProcessedNoteContent) -> some View {
            Text(content.mainStructuredContent.title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(AppColors.textColor)
        }
        
        private func sectionListView(content: ProcessedNoteContent) -> some View {
            let sectionsToShow = Array(content.mainStructuredContent.sections.prefix(3))
            
            return ForEach(0..<sectionsToShow.count, id: \.self) { index in
                sectionRowView(
                    section: sectionsToShow[index],
                    index: index
                )
            }
        }
        
        private func sectionRowView(section: ContentSection, index: Int) -> some View {
            HStack {
                Text("\(index + 1).")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(AppColors.primaryColor)
                
                Text(section.heading)
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
                
                Spacer()
                
                if !section.subsections.isEmpty {
                    Text("\(section.subsections.count) parts")
                        .font(.system(size: 12))
                        .foregroundColor(AppColors.primaryColor)
                }
            }
        }
        
        @ViewBuilder
        private func remainingSectionsView(content: ProcessedNoteContent) -> some View {
            let totalSections = content.mainStructuredContent.sections.count
            if totalSections > 3 {
                Text("... and \(totalSections - 3) more sections")
                    .font(.system(size: 12))
                    .foregroundColor(AppColors.primaryColor)
                    .italic()
            }
        }
        
        
        
    
    private func statsPreview(content: ProcessedNoteContent) -> some View {
        HStack(spacing: 24) {
            statItem(
                title: "Sections",
                value: "\(content.mainStructuredContent.sections.count)",
                icon: "list.bullet"
            )
            
//            statItem(
//                title: "Subsections",
//                value: "\(content.mainStructuredContent.totalSections)",
//                icon: "list.bullet.indent"
//            )
            
            statItem(
                title: "Read Time",
                value: "\(content.mainStructuredContent.estimatedReadTime)m",
                icon: "clock"
            )
            
            statItem(
                title: "Level",
                value: content.mainStructuredContent.difficulty.capitalized,
                icon: "chart.bar"
            )
        }
    }
    
    private func statItem(title: String, value: String, icon: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundColor(AppColors.primaryColor)
            
            Text(value)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(AppColors.textColor)
            
            Text(title)
                .font(.system(size: 12))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}


















class NoteAIProcessor: ObservableObject {

    func processNote(_ request: NoteProcessingRequest) async throws -> ProcessedNoteContent {
        let prompt = createFeynmanPrompt(for: request)

        // Claude via apps-api (OpenAI-shaped request; the model name is ignored server-side)
        let requestBody: [String: Any] = [
            "model": "gpt-4.1-mini-2025-04-14",
            "messages": [
                ["role": "system", "content": getSystemPrompt()],
                ["role": "user", "content": prompt]
            ],
            "temperature": 0.7,
            "max_tokens": 2000
        ]

        let content: String
        do {
            content = try await AppsAPI.chatContent(requestBody, json: true)
        } catch {
            throw ProcessingError.apiError(error.localizedDescription)
        }
        return try parseAIResponse(content)
    }

    

    

    
}















// MARK: - Updated System Prompt and AI Processor

extension NoteAIProcessor {
    private func getSystemPrompt() -> String {
            return """
            You are an expert educator specializing in the Feynman Technique. Your role is to transform complex learning materials into simple, structured notes that help students understand concepts deeply.

            The Feynman Technique involves:
            1. Breaking down complex concepts into simple terms
            2. Using analogies and examples from everyday life
            3. Identifying gaps in understanding
            4. Making connections between related concepts
            5. Explaining things as if teaching a child

            You MUST respond with valid JSON in the following EXACT structure:
            {
              "summary": "Brief overview of the main topic",
              "simplifiedExplanation": "Feynman-style explanation in simple terms",
              "mainStructuredContent": {
                "title": "Title of the Topic",
                "sections": [
                  {
                    "heading": "Section Title",
                    "content": "Overview content for this section, or null if this is just a container",
                    "subsections": [
                      {
                        "heading": "Subsection Title", 
                        "content": "Detailed explanation of this subsection",
                        "subsections": []
                      }
                    ]
                  }
                ]
              }
            }

            CRITICAL JSON REQUIREMENTS:
            - EVERY section object MUST include ALL THREE fields: "heading", "content", and "subsections"
            - "heading" is always a non-empty string
            - "content" can be a string or null
            - "subsections" is always an array (can be empty [])
            - Never omit any of these fields
            - If a section has no subsections, use "subsections": []
            - If a section has no content, use "content": null

            CONTENT REQUIREMENTS:
            - Each section MUST have either meaningful "content" OR meaningful "subsections"
            - If a section has subsections, its "content" can be null (acting as a container)
            - If a section has no subsections, it MUST have substantial "content"
            - Use simple, clear language throughout
            - Create at least 3-5 main sections
            - Don't nest subsections more than 2 levels deep
            """
        }

    
    
    private func validateStructuredContent(_ content: StructuredContent) throws {
        // Ensure we have a meaningful title
        guard !content.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ProcessingError.invalidJSON
        }
        
        // Ensure we have at least one section
        guard !content.sections.isEmpty else {
            throw ProcessingError.invalidJSON
        }
        
        // Validate each section
        for section in content.sections {
            try validateSection(section)
        }
    }
    
    private func validateSection(_ section: ContentSection) throws {
        // Each section must have a heading
        guard !section.heading.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ProcessingError.invalidJSON
        }
        
        // Each section should have either content OR subsections (or both)
        let hasContent = section.content?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        let hasSubsections = !section.subsections.isEmpty
        
        if !hasContent && !hasSubsections {
            print("Warning: Section '\(section.heading)' has no content or subsections")
        }
        
        // Validate subsections recursively
        for subsection in section.subsections {
            try validateSection(subsection)
        }
    }
}



// MARK: - Fixed JSON Encoding in ProcessedNoteService
extension ProcessedNoteService {
    func saveProcessedNote(
            _ processedContent: ProcessedNoteContent,
            from request: NoteProcessingRequest,
            userId: UUID
        ) async throws -> UUID {
            
            let noteId = UUID()
            let now = Date()
            let isoFormatter = ISO8601DateFormatter()
            let displayFormatter = DateFormatter()
            displayFormatter.dateStyle = .medium
            
            // For JSONB columns, send the actual object, not a JSON string
            struct NoteInsertWithJSONB: Encodable {
                let id: String
                let title: String
                let original_text_content: String
                let created_at: String
                let updated_at: String
                let user_id: String
                let note_type: String
                let icon_name: String
                let color_hex: String
                let summary: String
                let folder_id: String?
                let main_structured_content: StructuredContent  // Send as object for JSONB
                let simplified_explanation: String
                let source_url: String?
                let uploaded_file_path: String?
                let created_at_app: String
            }
            
            let noteInsert = NoteInsertWithJSONB(
                id: noteId.uuidString,
                title: request.title ?? "",
                original_text_content: request.originalContent ?? "",
                created_at: isoFormatter.string(from: now),
                updated_at: isoFormatter.string(from: now),
                user_id: userId.uuidString,
                note_type: request.noteType.rawValue.lowercased(),
                icon_name: request.iconName ?? "doc.text",
                color_hex: request.colorHex ?? "#007AFF",
                summary: processedContent.summary,
                folder_id: request.folderId?.uuidString,
                main_structured_content: processedContent.mainStructuredContent, // Direct object
                simplified_explanation: processedContent.simplifiedExplanation,
                source_url: request.sourceUrl,
                uploaded_file_path: nil,
                created_at_app: displayFormatter.string(from: now)
            )
            
            let noteResponse: [NoteResponse] = try await supabase
                .from("notes")
                .insert(noteInsert)
                .select("id")
                .execute()
                .value
            
            guard noteResponse.first != nil else {
                throw ProcessingError.databaseError("Failed to save note")
            }
            
            // Save related data
            try await saveTags(request.tags ?? [], for: noteId, userId: userId)
            
            if let transcriptData = request.transcriptData {
                try await saveTranscriptEntries(transcriptData, for: noteId)
            }
            
            return noteId
        }
        
        // Updated helper method for JSONB retrieval
        func getStructuredContent(from jsonValue: Any?) -> StructuredContent? {
            guard let jsonValue = jsonValue else {
                print("❌ No JSON value provided.")
                return nil
            }
            
            // Handle different possible formats from JSONB
            let data: Data
            
            if let jsonObject = jsonValue as? [String: Any] {
                // Direct object from JSONB
                do {
                    data = try JSONSerialization.data(withJSONObject: jsonObject)
                } catch {
                    print("❌ Failed to serialize JSON object: \(error)")
                    return nil
                }
            } else if let jsonString = jsonValue as? String {
                // String representation
                guard let stringData = jsonString.data(using: .utf8) else {
                    print("❌ Failed to convert JSON string to data.")
                    return nil
                }
                data = stringData
            } else {
                print("❌ Unknown JSON value type: \(type(of: jsonValue))")
                return nil
            }
            
            do {
                let decoder = JSONDecoder()
                let content = try decoder.decode(StructuredContent.self, from: data)
                print("✅ Successfully decoded structured content with \(content.sections.count) sections.")
                return content
            } catch {
                print("❌ Failed to decode structured content: \(error)")
                return nil
            }
        }
    
}


// MARK: - Updated AI Response Parsing

extension NoteAIProcessor {
    private func parseAIResponse(_ content: String) throws -> ProcessedNoteContent {
        print("Raw AI Response (first 500 chars):")
        print(String(content.prefix(500)))
        print("---")

        // 1. Clean the response string (remove markdown, trim whitespace)
        var cleanContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanContent.hasPrefix("```json") { cleanContent = String(cleanContent.dropFirst(7)) }
        if cleanContent.hasPrefix("```") { cleanContent = String(cleanContent.dropFirst(3)) }
        if cleanContent.hasSuffix("```") { cleanContent = String(cleanContent.dropLast(3)) }
        cleanContent = cleanContent.trimmingCharacters(in: .whitespacesAndNewlines)

        print("Cleaned Content (first 500 chars):")
        print(String(cleanContent.prefix(500)))
        print("---")

        guard let data = cleanContent.data(using: .utf8) else {
            print("❌ Error: Could not convert cleaned content to Data.")
            throw ProcessingError.invalidJSON
        }

        let decoder = JSONDecoder()

        // 2. Try decoding with the standard structure (StructuredContent as object)
        do {
            let result = try decoder.decode(ProcessedNoteContent.self, from: data)
            print("✅ Successfully decoded with standard structure.")
            let fixedContent = try validateAndFixStructuredContent(result.mainStructuredContent)
            return ProcessedNoteContent(
                summary: result.summary,
                simplifiedExplanation: result.simplifiedExplanation,
                mainStructuredContent: fixedContent
            )
        } catch let primaryError {
            print("⚠️ Initial decoding failed: \(primaryError). Attempting fallback...")

            // 3. Fallback: Try decoding with mainStructuredContent as a String
            struct TempProcessedNoteContent: Codable {
                let summary: String
                let simplifiedExplanation: String
                let mainStructuredContent: String
            }

            if let tempResult = try? decoder.decode(TempProcessedNoteContent.self, from: data) {
                print("✅ Successfully decoded with fallback structure (String).")
                // 4. If fallback succeeds, parse the inner JSON string
                guard let innerData = tempResult.mainStructuredContent.data(using: .utf8) else {
                    print("❌ Error: Could not convert inner JSON string to Data.")
                    throw ProcessingError.invalidJSON
                }
                
                if let innerContent = try? decoder.decode(StructuredContent.self, from: innerData) {
                    print("✅ Successfully parsed inner JSON string.")
                    let fixedContent = try validateAndFixStructuredContent(innerContent)
                    return ProcessedNoteContent(
                        summary: tempResult.summary,
                        simplifiedExplanation: tempResult.simplifiedExplanation,
                        mainStructuredContent: fixedContent
                    )
                } else {
                    print("❌ Error: Failed to parse inner JSON string into StructuredContent.")
                    throw ProcessingError.invalidJSON
                }
            } else {
                // 5. If both attempts fail, throw the error
                print("❌ Error: Fallback decoding also failed. Final error: \(primaryError)")
                throw ProcessingError.invalidJSON
            }
        }
    }

    // Ensures `subsections` arrays are present and validates structure
    private func validateAndFixStructuredContent(_ content: StructuredContent) throws -> StructuredContent {
        let fixedSections = content.sections.map { section in
            return fixSectionRecursively(section)
        }
        
        let validatedContent = StructuredContent(title: content.title, sections: fixedSections)
        try validateStructuredContent(validatedContent) // Re-validate after fixing
        return validatedContent
    }

    // Recursively ensures subsections are not nil
    private func fixSectionRecursively(_ section: ContentSection) -> ContentSection {
        return ContentSection(
            heading: section.heading,
            content: section.content,
            subsections: section.subsections.map { fixSectionRecursively($0) }
        )
    }

}

// MARK: - Updated Prompt with Examples
extension NoteAIProcessor {
    private func createFeynmanPrompt(for request: NoteProcessingRequest) -> String {
        var prompt = """
        Transform the following content into well-structured learning notes using the Feynman Technique.
        
        Title: \(request.title)
        Content Type: \(request.noteType.rawValue)
        
        Original Content:
        \(request.originalContent)
        """

        if !(request.tags?.isEmpty ?? true) {
            prompt += "\n\nTags: \(request.tags?.joined(separator: ", "))"
        }

        if let transcriptData = request.transcriptData {
            prompt += "\n\nNote: This content comes from an audio/video source with timing information available."
        }

        prompt += """
        
        Please create structured educational content following this EXACT format:

        EXAMPLE of correct JSON structure:
        {
          "summary": "Brief summary here",
          "simplifiedExplanation": "Simple explanation here", 
          "mainStructuredContent": {
            "title": "Topic Title",
            "sections": [
              {
                "heading": "Overview",
                "content": "Main overview content here",
                "subsections": []
              },
              {
                "heading": "Key Concepts", 
                "content": null,
                "subsections": [
                  {
                    "heading": "Concept 1",
                    "content": "Explanation of concept 1",
                    "subsections": []
                  },
                  {
                    "heading": "Concept 2", 
                    "content": "Explanation of concept 2",
                    "subsections": []
                  }
                ]
              }
            ]
          }
        }

        REQUIREMENTS:
        - Every section MUST have "heading", "content", and "subsections" fields
        - Use "content": null for container sections with subsections
        - Use "subsections": [] for sections with no subsections  
        - Create 3-5 main sections
        - Keep explanations simple and clear
        - Focus on understanding over memorization
        """

        return prompt
    }
}


struct NoteInsert: Encodable {
    let id: String
    let title: String
    let original_text_content: String
    let created_at: String
    let updated_at: String
    let user_id: String
    let note_type: String
    let icon_name: String
    let color_hex: String
    let summary: String
    let folder_id: String?
    let main_structured_content: String  // Clean JSON string
    let simplified_explanation: String
    let source_url: String?
    let uploaded_file_path: String?
    let created_at_app: String
}

struct NoteResponse: Codable {
    let id: UUID
}
