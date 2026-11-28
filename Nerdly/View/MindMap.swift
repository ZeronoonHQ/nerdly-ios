//
//  MindMap.swift
//  Nerdly
//
//  Created by Fort on 22/05/2025.
//

import Foundation
import SwiftUI
import CoreGraphics
import Supabase
import AnyCodable

// MARK: - Data Models

struct MindMapData: Codable, Identifiable {
    let id: UUID
    let userId: UUID
    let noteId: UUID
    let title: String
    let sourceType: String
    let sourceRef: String
    let treeJson: MindMapNode
    let createdAt: Date
    let updatedAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id, title
        case treeJson = "tree_json"
        case userId = "user_id"
        case noteId = "note_id"
        case sourceType = "source_type"
        case sourceRef = "source_ref"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

}

struct MindMapDataRaw: Codable, Identifiable {
    let id: UUID
    let userId: UUID
    let noteId: UUID
    let title: String
    let sourceType: String
    let sourceRef: String
    let treeJson: [String: AnyCodable] // Or use `Any`, or `[String: Any]` with custom decoder
    let createdAt: Date
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id, title
        case treeJson = "tree_json"
        case userId = "user_id"
        case noteId = "note_id"
        case sourceType = "source_type"
        case sourceRef = "source_ref"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
    
}


struct MindMapNode: Codable, Identifiable {
    let id: UUID
    let topic: String
    let summary: String
    let children: [MindMapNode]

    enum CodingKeys: String, CodingKey {
        case id
        case topic, summary, children
    }

    init(id: UUID = UUID(), topic: String, summary: String, children: [MindMapNode] = []) {
        self.id = id
        self.topic = topic
        self.summary = summary
        self.children = children
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? container.decode(UUID.self, forKey: .id)) ?? UUID()
        topic = try container.decode(String.self, forKey: .topic)
        summary = try container.decode(String.self, forKey: .summary)
        children = try container.decode([MindMapNode].self, forKey: .children)
    }
}



// MARK: - Note Data Structure (for fetching transcript)
struct NoteData: Codable {
    let id: UUID
    let userId: UUID
    let title: String
    let transcript: String?
    let content: String?
    let sourceType: String?
    let createdAt: Date
    let updatedAt: Date
    
    enum CodingKeys: String, CodingKey {
        case id, title, transcript, content
        case userId = "user_id"
        case sourceType = "source_type"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

// MARK: - AI Service for generating mindmaps
class MindMapAIService {
    private let supabaseClient = SupabaseManager.shared.client
    
    func generateMindMapFromTranscript(_ transcript: String) async throws -> MindMapNode {
        let systemPrompt = """
        You are an expert assistant trained in creating mind maps from transcripts using the Feynman technique. 
        Your task is to analyze a given transcript and return a well-structured mind map in JSON format.

        ✅ Requirements:
        - Start with a **main topic** summarizing the entire transcript.
        - Include **5 or more subtopics** that represent the key concepts or sections.
        - Each subtopic can have **nested subtopics**, as needed.
        - Use **concise topic labels** (2–4 words), no long sentences.
        - Use **short summaries** (1–2 sentences max) to explain each topic or subtopic.
        - Ensure all nodes are organized clearly as if displayed in a visual mind map.
        - Do not include any explanation or formatting outside the JSON.

        📦 Output Format (strictly follow this JSON schema):

        {
          "topic": "Main Topic",
          "summary": "Short summary of the transcript.",
          "children": [
            {
              "topic": "Subtopic",
              "summary": "Summary of subtopic.",
              "children": [
                {
                  "topic": "Nested Subtopic",
                  "summary": "Short explanation.",
                  "children": []
                }
              ]
            }
          ]
        }
        """

        let prompt = """
        Here is the transcript to convert into a mind map:

        \"\"
        \(transcript)
        \"\"
        """


        let requestBody: [String: Any] = [
            "model": "gpt-4.1-mini-2025-04-14",
//            "model": "gpt-4o",
            "messages": [
                [
                    "role": "system",
                    "content": systemPrompt
                ],
                [
                    "role": "user",
                    "content": prompt
                ]
            ],
            "max_tokens": 1000,
            "temperature": 0.7
        ]

        let response = await makeOpenAIRequest(body: requestBody, json: true)

        guard
            let choices = response["choices"] as? [[String: Any]],
            let message = choices.first?["message"] as? [String: Any],
            let content = message["content"] as? String,
            let jsonData = content.data(using: .utf8)
        else {
            throw NSError(domain: "MindMapError", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid response from OpenAI"])
        }

        let mindMap = try JSONDecoder().decode(MindMapNode.self, from: jsonData)
        return mindMap
    }
    
    /// Claude via apps-api (OpenAI-shaped request and reply; no API key in the app).
    private func makeOpenAIRequest(body: [String: Any], json: Bool = false) async -> [String: Any] {
        await AppsAPI.chat(body, json: json)
    }

    
    private func extractTopicsFromTranscript(_ lines: [String]) -> [TopicData] {
        // Simple extraction logic - replace with AI analysis
        var topics: [TopicData] = []
        var currentTopic: String?
        var currentContent: [String] = []
        
        for line in lines {
            // Look for potential topic headers (lines that are shorter and might be titles)
            if line.count < 50 && !line.contains(".") && line.count > 5 {
                // Save previous topic if exists
                if let topic = currentTopic, !currentContent.isEmpty {
                    topics.append(createTopicData(topic: topic, content: currentContent))
                }
                currentTopic = line
                currentContent = []
            } else {
                currentContent.append(line)
            }
        }
        
        // Save last topic
        if let topic = currentTopic, !currentContent.isEmpty {
            topics.append(createTopicData(topic: topic, content: currentContent))
        }
        
        // If no clear topics found, create default structure
        if topics.isEmpty {
            let allContent = lines.joined(separator: " ")
            let chunks = allContent.components(separatedBy: ". ").prefix(3)
            
            for (index, chunk) in chunks.enumerated() {
                let topic = "Key Point \(index + 1)"
                let summary = createFeynmanSummary(from: chunk)
                topics.append(TopicData(topic: topic, summary: summary, subtopics: []))
            }
        }
        
        return topics
    }
    
    private func createTopicData(topic: String, content: [String]) -> TopicData {
        let combinedContent = content.joined(separator: " ")
        let summary = createFeynmanSummary(from: combinedContent)
        
        // Extract potential subtopics (simple approach)
        let sentences = combinedContent.components(separatedBy: ". ").prefix(2)
        let subtopics = sentences.map { sentence in
            SubtopicData(
                topic: extractKeyPhrase(from: sentence),
                summary: createFeynmanSummary(from: sentence)
            )
        }
        
        return TopicData(topic: topic, summary: summary, subtopics: Array(subtopics))
    }
    
    private func createFeynmanSummary(from text: String) -> String {
        // Simple summarization - in production, use AI to create Feynman-style explanations
        let words = text.components(separatedBy: .whitespaces).prefix(20)
        let summary = words.joined(separator: " ")
        return summary.isEmpty ? "Key concept explained in simple terms" : "\(summary)..."
    }
    
    private func extractKeyPhrase(from sentence: String) -> String {
        let words = sentence.components(separatedBy: .whitespaces).prefix(3)
        return words.joined(separator: " ").capitalized
    }
}

struct TopicData {
    let topic: String
    let summary: String
    let subtopics: [SubtopicData]
}

struct SubtopicData {
    let topic: String
    let summary: String
}

// MARK: - Async Data Service
class MindMapService: ObservableObject {
    @Published var mindmap: MindMapData?
    @Published var mindmaps: [MindMapData] = []
    @Published var isLoading: Bool = false
    @Published var error: String?
    
    private let supabase = SupabaseManager.shared.client
    private let aiService = MindMapAIService()
    
    // Fetch or generate mindmap for a specific note
    func fetchMindMapForNote(noteId: UUID) async {
        await MainActor.run {
            isLoading = true
            error = nil
        }
        
        do {
            // First, check if mindmap already exists for this note
            
            if let existingMindMap = try await fetchExistingMindMap(for: noteId) {
                
                await MainActor.run {
                    self.mindmap = existingMindMap
                    self.isLoading = false
                }
                return
            }

            
            
            
            // If no mindmap exists, generate one from the note's transcript
            let generatedMindMap = try await generateMindMapFromNote(noteId: noteId)
            
            
            
            await MainActor.run {
                self.mindmap = generatedMindMap
                self.isLoading = false
            }
            
            print("existingMindMap2")
            
        } catch {
            await MainActor.run {
                self.error = "Failed to load mindmap: \(error.localizedDescription)"
                self.isLoading = false
            }
        }
    }
    
    private func fetchExistingMindMap(for noteId: UUID) async throws -> MindMapData? {
        print("Start Map")
        
        let response: [MindMapDataRaw] = try await supabase
            .from("mindmaps")
            .select()
            .eq("note_id", value: noteId.uuidString)
            .execute()
            .value
        
        print("Response:", response)
        
        guard !response.isEmpty else { return nil }


        guard let raw = response.first else { return nil }
        

        // Convert AnyCodable dictionary to usable JSON
        func toAnyDictionary(_ dict: [String: AnyCodable]) -> [String: Any] {
            dict.mapValues { $0.value }
        }

        let anyDict = toAnyDictionary(raw.treeJson)
        let jsonData = try JSONSerialization.data(withJSONObject: anyDict)
        let decodedTree = try JSONDecoder().decode(MindMapNode.self, from: jsonData)
        
        
        
        
        

        return MindMapData(
            id: raw.id,
            userId: raw.userId,
            noteId: raw.noteId,
            title: raw.title,
            sourceType: raw.sourceType,
            sourceRef: raw.sourceRef,
            treeJson: decodedTree,
            createdAt: raw.createdAt,
            updatedAt: raw.updatedAt
        )
    }




    
    private func generateMindMapFromNote(noteId: UUID) async throws -> MindMapData {
        // Fetch the note's transcript/content
        let noteResponse: [DatabaseNote] = try await supabase
            .from("notes") // Adjust table name as needed
            .select()
            .eq("id", value: noteId.uuidString)
            .execute()
            .value
        
        print(noteResponse)
        
        guard let note = noteResponse.first else {
            throw MindMapError.noteNotFound
        }
        
        // Get transcript or content
        let content = note.original_text_content ?? note.summary ?? ""
        
        guard !content.isEmpty else {
            throw MindMapError.noContentAvailable
        }
        
        // Generate mindmap using AI service
        let treeJson = try await aiService.generateMindMapFromTranscript(content)
        
        // Create and save the mindmap
        let newMindMap = MindMapData(
            id: UUID(),
            userId: note.user_id,
            noteId: noteId,
            title: "Mind Map: \(note.title)",
            sourceType: note.note_type ?? "note",
            sourceRef: note.title,
            treeJson: treeJson,
            createdAt: Date(),
            updatedAt: Date()
        )
        
        // Save to database
        try await saveMindMapToDatabase(newMindMap)
        
        return newMindMap
    }
    
    private func saveMindMapToDatabase(_ mindMap: MindMapData) async throws {
        let _ = try await supabase
            .from("mindmaps")
            .insert(mindMap)
            .execute()
    }
    
    func updateMindMap(_ mindMap: MindMapData) async throws {
        let updatedMindMap = MindMapData(
            id: mindMap.id,
            userId: mindMap.userId,
            noteId: mindMap.noteId,
            title: mindMap.title,
            sourceType: mindMap.sourceType,
            sourceRef: mindMap.sourceRef,
            treeJson: mindMap.treeJson,
            createdAt: mindMap.createdAt,
            updatedAt: Date()
        )
        
        let _ = try await supabase
            .from("mindmaps")
            .update(updatedMindMap)
            .eq("id", value: mindMap.id.uuidString)
            .execute()
        
        await MainActor.run {
            self.mindmap = updatedMindMap
        }
    }
    
    // Fixed fetchMindMaps to properly load from Supabase
    func fetchMindMaps() async {
        await MainActor.run {
            isLoading = true
            error = nil
        }
        
        do {
            let response: [MindMapData] = try await supabase
                .from("mindmaps")
                .select()
                .order("updated_at", ascending: false)
                .execute()
                .value
            
            await MainActor.run {
                self.mindmaps = response
                self.isLoading = false
            }
            
        } catch {
            await MainActor.run {
                self.error = "Failed to load mind maps: \(error.localizedDescription)"
                self.isLoading = false
                // Fallback to demo data if Supabase fails
                self.loadDemoData()
            }
        }
    }
    
    private func loadDemoData() {
        let demoNode = MindMapNode(
            topic: "Sample Mind Map",
            summary: "This is a demonstration of how mind maps work using the Feynman Technique",
            children: [
                MindMapNode(
                    topic: "Key Concept 1",
                    summary: "First important idea explained simply",
                    children: []
                ),
                MindMapNode(
                    topic: "Key Concept 2",
                    summary: "Second important idea broken down",
                    children: []
                )
            ]
        )
        
        let demoMindMap = MindMapData(
            id: UUID(),
            userId: UUID(uuidString: "e32dc4ce-aaa2-4321-8893-7bea83952b68") ?? UUID(),
            noteId: UUID(uuidString: "11111111-1111-1111-1111-111111111111") ?? UUID(),
            title: "Demo Mind Map",
            sourceType: "demo",
            sourceRef: "sample_data",
            treeJson: demoNode,
            createdAt: Date(),
            updatedAt: Date()
        )
        
        mindmaps = [demoMindMap]
    }
    
    func createMindMap(title: String, sourceType: String, sourceRef: String, treeJson: MindMapNode) async {
        
        let userId = supabase.auth.currentUser?.id
        
        // Get current user ID - replace with actual auth
        let currentUserId = userId ?? UUID()
        let noteId = UUID(uuidString: "11111111-1111-1111-1111-111111111111") ?? UUID()
        
        let newMindMap = MindMapData(
            id: UUID(),
            userId: currentUserId,
            noteId: noteId,
            title: title,
            sourceType: sourceType,
            sourceRef: sourceRef,
            treeJson: treeJson,
            createdAt: Date(),
            updatedAt: Date()
        )
        
        do {
            try await saveMindMapToDatabase(newMindMap)
            await MainActor.run {
                self.mindmaps.insert(newMindMap, at: 0)
            }
        } catch {
            await MainActor.run {
                self.error = "Failed to create mind map: \(error.localizedDescription)"
            }
        }
    }
}

enum MindMapError: LocalizedError {
    case noteNotFound
    case noContentAvailable
    case aiServiceError(String)
    case databaseError(String)
    
    var errorDescription: String? {
        switch self {
        case .noteNotFound:
            return "Note not found"
        case .noContentAvailable:
            return "No content available to generate mindmap"
        case .aiServiceError(let message):
            return "AI Service Error: \(message)"
        case .databaseError(let message):
            return "Database Error: \(message)"
        }
    }
}

// MARK: - List View
class MindMapList: ObservableObject {
    @Published var service = MindMapService()
    
    func addMindMap() {
        let demoNode = MindMapNode(
            topic: "New Topic",
            summary: "Click to edit this summary using the Feynman Technique",
            children: []
        )
        
        Task {
            await service.createMindMap(
                title: "New Mind Map",
                sourceType: "manual",
                sourceRef: "user_created",
                treeJson: demoNode
            )
        }
    }
}

struct MindMapListView: View {
    @StateObject var mindMapList: MindMapList = .init()
    
    var body: some View {
        NavigationView {
            VStack {
                if mindMapList.service.isLoading {
                    ProgressView("Loading mind maps...")
                        .foregroundColor(AppColors.primaryColor)
                } else if let error = mindMapList.service.error {
                    VStack(spacing: 16) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.largeTitle)
                            .foregroundColor(AppColors.primaryColor)
                        
                        Text("Error Loading Mind Maps")
                            .font(.headline)
                            .foregroundColor(AppColors.textColor)
                        
                        Text(error)
                            .font(.subheadline)
                            .foregroundColor(AppColors.textColor.opacity(0.7))
                            .multilineTextAlignment(.center)
                        
                        Button("Try Again") {
                            Task {
                                await mindMapList.service.fetchMindMaps()
                            }
                        }
                        .buttonStyle(AppButtonStyle(color: AppColors.primaryColor))
                    }
                    .padding()
                } else {
                    List(mindMapList.service.mindmaps) { mindMap in
                        NavigationLink(destination: SurfaceView(mindMapData: mindMap)) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(mindMap.title)
                                    .font(.headline)
                                    .foregroundColor(AppColors.textColor)
                                
                                Text(mindMap.treeJson.summary)
                                    .font(.subheadline)
                                    .foregroundColor(AppColors.textColor.opacity(0.7))
                                    .lineLimit(2)
                                
                                HStack {
                                    Label(mindMap.sourceType.capitalized, systemImage: iconForSourceType(mindMap.sourceType))
                                        .font(.caption)
                                        .foregroundColor(AppColors.primaryColor)
                                    
                                    Spacer()
                                    
                                    Text(mindMap.updatedAt, style: .relative)
                                        .font(.caption)
                                        .foregroundColor(AppColors.textColor.opacity(0.5))
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .listStyle(PlainListStyle())
                }
            }
            .navigationTitle("Mind Maps")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Add Mind Map") {
                        mindMapList.addMindMap()
                    }
                    .foregroundColor(AppColors.primaryColor)
                }
            }
            .task {
                await mindMapList.service.fetchMindMaps()
            }
        }
        .navigationViewStyle(.stack)
    }
    
    func iconForSourceType(_ type: String) -> String {
        switch type.lowercased() {
        case "pdf": return "doc.fill"
        case "audio": return "waveform"
        case "youtube": return "play.rectangle.fill"
        default: return "doc.text.fill"
        }
    }
}

struct MindMapCanvasView: View {
    let mindMapData: MindMapData
    @ObservedObject var selection: SelectionHandler
    @StateObject private var mesh: Mesh
    
    @Binding var portalPosition: CGPoint
    @Binding var dragOffset: CGSize
    @Binding var isDragging: Bool
    @Binding var isDraggingMesh: Bool
    @Binding var zoomScale: CGFloat
    @Binding var initialZoomScale: CGFloat?
    @Binding var initialPortalPosition: CGPoint?
    
    let onUpdateMindMap: (MindMapData) -> Void
    
    init(
        mindMapData: MindMapData,
        selection: SelectionHandler,
        portalPosition: Binding<CGPoint>,
        dragOffset: Binding<CGSize>,
        isDragging: Binding<Bool>,
        isDraggingMesh: Binding<Bool>,
        zoomScale: Binding<CGFloat>,
        initialZoomScale: Binding<CGFloat?>,
        initialPortalPosition: Binding<CGPoint?>,
        onUpdateMindMap: @escaping (MindMapData) -> Void
    ) {
        self.mindMapData = mindMapData
        self.selection = selection
        self._portalPosition = portalPosition
        self._dragOffset = dragOffset
        self._isDragging = isDragging
        self._isDraggingMesh = isDraggingMesh
        self._zoomScale = zoomScale
        self._initialZoomScale = initialZoomScale
        self._initialPortalPosition = initialPortalPosition
        self.onUpdateMindMap = onUpdateMindMap
        self._mesh = StateObject(wrappedValue: Mesh(from: mindMapData.treeJson))
    }
    
    var body: some View {
        VStack(spacing: 16) {
            // Edit controls
            VStack(spacing: 12) {
                TextField("Edit node text...", text: $selection.editingText, onCommit: {
                    if let node = selection.onlySelectedNode(in: mesh) {
                        mesh.updateNodeText(node, string: selection.editingText)
                        // Update the mindmap data and save to database
                        let updatedTreeJson = mesh.toMindMapNode()
                        let updatedMindMap = MindMapData(
                            id: mindMapData.id,
                            userId: mindMapData.userId,
                            noteId: mindMapData.noteId,
                            title: mindMapData.title,
                            sourceType: mindMapData.sourceType,
                            sourceRef: mindMapData.sourceRef,
                            treeJson: updatedTreeJson,
                            createdAt: mindMapData.createdAt,
                            updatedAt: Date()
                        )
                        onUpdateMindMap(updatedMindMap)
                    }
                })
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .accentColor(AppColors.primaryColor)
                
                HStack {
                    Button("Optimize Layout") {
                        optimizeLayout()
                    }
                    .buttonStyle(AppButtonStyle(color: AppColors.secondaryColor))
                    
                    Spacer()
                    
                    Button("Reset View") {
                        withAnimation(.easeInOut(duration: 0.5)) {
                            portalPosition = .zero
                            zoomScale = 1.0
                        }
                    }
                    .buttonStyle(AppButtonStyle(color: AppColors.secondaryColor))
                    
                    
                }
            }
            .padding(.horizontal)
            .padding(.top)
            
            // Mind map canvas
            GeometryReader { geometry in
                ZStack {
                    // Background
                    Rectangle()
                        .fill(AppColors.thirdColor)
                        .ignoresSafeArea()
                    
                    // Mind map content
                    MapView(selection: selection, mesh: mesh)
                        .scaleEffect(zoomScale)
                        .offset(
                            x: portalPosition.x + dragOffset.width,
                            y: portalPosition.y + dragOffset.height
                        )
                        .animation(.easeInOut(duration: 0.1), value: portalPosition)
                }
                .gesture(
                    DragGesture()
                        .onChanged { value in
                            processDragChange(value, containerSize: geometry.size)
                        }
                        .onEnded { value in
                            processDragEnd(value)
                        }
                )
                .gesture(
                    MagnificationGesture()
                        .onChanged { value in
                            if initialZoomScale == nil {
                                initialZoomScale = zoomScale
                                initialPortalPosition = portalPosition
                            }
                            processScaleChange(value)
                        }
                        .onEnded { value in
                            processScaleChange(value)
                            initialZoomScale = nil
                            initialPortalPosition = nil
                        }
                )
            }
        }
        .background(AppColors.lightGray.ignoresSafeArea())
    }
    
    // Gesture handling methods
    private func distance(from pointA: CGPoint, to pointB: CGPoint) -> CGFloat {
        let xdelta = pow(pointA.x - pointB.x, 2)
        let ydelta = pow(pointA.y - pointB.y, 2)
        return sqrt(xdelta + ydelta)
    }
    
    private func hitTest(point: CGPoint, parent: CGSize) -> Node? {
        for node in mesh.nodes {
            let endPoint = node.position
                .scaledFrom(zoomScale)
                .alignCenterInParent(parent)
                .translatedBy(x: portalPosition.x, y: portalPosition.y)
            let dist = distance(from: point, to: endPoint) / zoomScale
            
            if dist < NodeView.width / 2.0 {
                return node
            }
        }
        return nil
    }
    
    private func processNodeTranslation(_ translation: CGSize) {
        guard !selection.draggingNodes.isEmpty else { return }
        let scaledTranslation = translation.scaledDownTo(zoomScale)
        mesh.processNodeTranslation(scaledTranslation, nodes: selection.draggingNodes)
    }
    
    private func processDragChange(_ value: DragGesture.Value, containerSize: CGSize) {
        if !isDragging {
            isDragging = true
            
            if let node = hitTest(point: value.startLocation, parent: containerSize) {
                isDraggingMesh = false
                selection.selectNode(node)
                selection.startDragging(mesh)
            } else {
                isDraggingMesh = true
            }
        }
        
        if isDraggingMesh {
            dragOffset = value.translation
        } else {
            processNodeTranslation(value.translation)
        }
    }
    
    private func processDragEnd(_ value: DragGesture.Value) {
        isDragging = false
        dragOffset = .zero
        
        if isDraggingMesh {
            portalPosition = CGPoint(
                x: portalPosition.x + value.translation.width,
                y: portalPosition.y + value.translation.height
            )
        } else {
            processNodeTranslation(value.translation)
            selection.stopDragging(mesh)
        }
    }
    
    private func scaledOffset(_ scale: CGFloat, initialValue: CGPoint) -> CGPoint {
        let newx = initialValue.x * scale
        let newy = initialValue.y * scale
        return CGPoint(x: newx, y: newy)
    }
    
    private func clampedScale(_ scale: CGFloat, initialValue: CGFloat?) -> (scale: CGFloat, didClamp: Bool) {
        let minScale: CGFloat = 0.3
        let maxScale: CGFloat = 3.0
        let raw = scale.magnitude * (initialValue ?? maxScale)
        let value = max(minScale, min(maxScale, raw))
        let didClamp = raw != value
        return (value, didClamp)
    }
    
    private func processScaleChange(_ value: CGFloat) {
        let clamped = clampedScale(value, initialValue: initialZoomScale)
        zoomScale = clamped.scale
        if !clamped.didClamp, let point = initialPortalPosition {
            portalPosition = scaledOffset(value, initialValue: point)
        }
    }
    
    private func optimizeLayout() {
        mesh.optimizeLayout()
    }
}

struct NoteMindMapView: View {
    let noteId: UUID
    let noteTitle: String
    
    @StateObject private var mindMapService = MindMapService()
    @StateObject private var selection: SelectionHandler = SelectionHandler()
    
    
    // Dragging
    @State var portalPosition: CGPoint = .zero
    @State var dragOffset: CGSize = .zero
    @State var isDragging: Bool = false
    @State var isDraggingMesh: Bool = false
    
    // Zooming
    @State var zoomScale: CGFloat = 1.0
    @State var initialZoomScale: CGFloat?
    @State var initialPortalPosition: CGPoint?
    
    var body: some View {
        VStack {
            if mindMapService.isLoading {
                VStack(spacing: 16) {
                    ProgressView()
                        .scaleEffect(1.5)
                    Text("Generating mind map...")
                        .font(.headline)
                        .foregroundColor(AppColors.textColor)
                    Text("Analyzing your note using the Feynman Technique")
                        .font(.subheadline)
                        .foregroundColor(AppColors.textColor.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(AppColors.lightGray.ignoresSafeArea())
                
            } else if let error = mindMapService.error {
                VStack(spacing: 16) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.largeTitle)
                        .foregroundColor(AppColors.primaryColor)
                    
                    Text("Error Loading Mind Map")
                        .font(.headline)
                        .foregroundColor(AppColors.textColor)
                    
                    Text(error)
                        .font(.subheadline)
                        .foregroundColor(AppColors.textColor.opacity(0.7))
                        .multilineTextAlignment(.center)
                    
                    Button("Try Again") {
                        Task {
                            await mindMapService.fetchMindMapForNote(noteId: noteId)
                        }
                    }
                    .buttonStyle(AppButtonStyle(color: AppColors.primaryColor))
                }
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(AppColors.lightGray.ignoresSafeArea())
                
            } else if let mindMapData = mindMapService.mindmap {
                MindMapCanvasView(
                    mindMapData: mindMapData,
                    selection: selection,
                    portalPosition: $portalPosition,
                    dragOffset: $dragOffset,
                    isDragging: $isDragging,
                    isDraggingMesh: $isDraggingMesh,
                    zoomScale: $zoomScale,
                    initialZoomScale: $initialZoomScale,
                    initialPortalPosition: $initialPortalPosition,
                    onUpdateMindMap: { updatedMindMap in
                        Task {
                            try await mindMapService.updateMindMap(updatedMindMap)
                        }
                    }
                )
            }
        }
        .navigationTitle("Mind Map")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await mindMapService.fetchMindMapForNote(noteId: noteId)
        }
    }
}

// MARK: - Surface View (Main Mind Map Canvas)
struct SurfaceView: View {
    let mindMapData: MindMapData
    @StateObject private var mesh: Mesh
    @StateObject private var selection: SelectionHandler = SelectionHandler()
    
    // Dragging
    @State var portalPosition: CGPoint = .zero
    @State var dragOffset: CGSize = .zero
    @State var isDragging: Bool = false
    @State var isDraggingMesh: Bool = false
    
    // Zooming
    @State var zoomScale: CGFloat = 1.0
    @State var initialZoomScale: CGFloat?
    @State var initialPortalPosition: CGPoint?
    
    init(mindMapData: MindMapData) {
        self.mindMapData = mindMapData
        self._mesh = StateObject(wrappedValue: Mesh(from: mindMapData.treeJson))
    }
    
    var body: some View {
        VStack(spacing: 16) {
            // Edit controls
            VStack(spacing: 12) {
                TextField("Edit node text...", text: $selection.editingText, onCommit: {
                    if let node = selection.onlySelectedNode(in: mesh) {
                        mesh.updateNodeText(node, string: selection.editingText)
                    }
                })
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .accentColor(AppColors.primaryColor)
                
                HStack {
                    Button("Optimize Layout") {
                        optimizeLayout()
                    }
                    .buttonStyle(AppButtonStyle(color: AppColors.secondaryColor))
                    
                    Spacer()
                    
                    Button("Reset View") {
                        withAnimation(.easeInOut(duration: 0.5)) {
                            portalPosition = .zero
                            zoomScale = 1.0
                        }
                    }
                    .buttonStyle(AppButtonStyle(color: AppColors.secondaryColor))
                }
            }
            .padding(.horizontal)
            .padding(.top)
            
            // Mind map canvas
            GeometryReader { geometry in
                ZStack {
                    // Background
                    Rectangle()
                        .fill(AppColors.thirdColor)
                        .ignoresSafeArea()
                    
                    // Mind map content
                    MapView(selection: selection, mesh: mesh)
                        .scaleEffect(zoomScale)
                        .offset(
                            x: portalPosition.x + dragOffset.width,
                            y: portalPosition.y + dragOffset.height
                        )
                        .animation(.easeInOut(duration: 0.1), value: portalPosition)
                }
                .gesture(
                    DragGesture()
                        .onChanged { value in
                            processDragChange(value, containerSize: geometry.size)
                        }
                        .onEnded { value in
                            processDragEnd(value)
                        }
                )
                .gesture(
                    MagnificationGesture()
                        .onChanged { value in
                            if initialZoomScale == nil {
                                initialZoomScale = zoomScale
                                initialPortalPosition = portalPosition
                            }
                            processScaleChange(value)
                        }
                        .onEnded { value in
                            processScaleChange(value)
                            initialZoomScale = nil
                            initialPortalPosition = nil
                        }
                )
            }
        }
        .navigationTitle(mindMapData.title)
        .navigationBarTitleDisplayMode(.inline)
        .background(AppColors.lightGray.ignoresSafeArea())
    }
}

// MARK: - Button Style
struct AppButtonStyle: ButtonStyle {
    let color: Color
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(color)
            .foregroundColor(.white)
            .cornerRadius(8)
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
    }
}

// MARK: - Surface View Extensions (Gesture Handling)
private extension SurfaceView {
    func distance(from pointA: CGPoint, to pointB: CGPoint) -> CGFloat {
        let xdelta = pow(pointA.x - pointB.x, 2)
        let ydelta = pow(pointA.y - pointB.y, 2)
        return sqrt(xdelta + ydelta)
    }
    
    func hitTest(point: CGPoint, parent: CGSize) -> Node? {
        for node in mesh.nodes {
            let endPoint = node.position
                .scaledFrom(zoomScale)
                .alignCenterInParent(parent)
                .translatedBy(x: portalPosition.x, y: portalPosition.y)
            let dist = distance(from: point, to: endPoint) / zoomScale
            
            if dist < NodeView.width / 2.0 {
                return node
            }
        }
        return nil
    }
    
    func processNodeTranslation(_ translation: CGSize) {
        guard !selection.draggingNodes.isEmpty else { return }
        let scaledTranslation = translation.scaledDownTo(zoomScale)
        mesh.processNodeTranslation(scaledTranslation, nodes: selection.draggingNodes)
    }
    
    func processDragChange(_ value: DragGesture.Value, containerSize: CGSize) {
        if !isDragging {
            isDragging = true
            
            if let node = hitTest(point: value.startLocation, parent: containerSize) {
                isDraggingMesh = false
                selection.selectNode(node)
                selection.startDragging(mesh)
            } else {
                isDraggingMesh = true
            }
        }
        
        if isDraggingMesh {
            dragOffset = value.translation
        } else {
            processNodeTranslation(value.translation)
        }
    }
    
    func processDragEnd(_ value: DragGesture.Value) {
        isDragging = false
        dragOffset = .zero
        
        if isDraggingMesh {
            portalPosition = CGPoint(
                x: portalPosition.x + value.translation.width,
                y: portalPosition.y + value.translation.height
            )
        } else {
            processNodeTranslation(value.translation)
            selection.stopDragging(mesh)
        }
    }
    
    func scaledOffset(_ scale: CGFloat, initialValue: CGPoint) -> CGPoint {
        let newx = initialValue.x * scale
        let newy = initialValue.y * scale
        return CGPoint(x: newx, y: newy)
    }
    
    func clampedScale(_ scale: CGFloat, initialValue: CGFloat?) -> (scale: CGFloat, didClamp: Bool) {
        let minScale: CGFloat = 0.3
        let maxScale: CGFloat = 3.0
        let raw = scale.magnitude * (initialValue ?? maxScale)
        let value = max(minScale, min(maxScale, raw))
        let didClamp = raw != value
        return (value, didClamp)
    }
    
    func processScaleChange(_ value: CGFloat) {
        let clamped = clampedScale(value, initialValue: initialZoomScale)
        zoomScale = clamped.scale
        if !clamped.didClamp, let point = initialPortalPosition {
            portalPosition = scaledOffset(value, initialValue: point)
        }
    }
    
    private func optimizeLayout() {
        mesh.optimizeLayout()
    }

    
}

// MARK: - Node View
struct NodeView: View {
    static let width = CGFloat(120)
    static let minHeight = CGFloat(80)
    
    @State var node: Node
    @ObservedObject var selection: SelectionHandler
    
    var isSelected: Bool {
        return selection.isNodeSelected(node)
    }
    
    var body: some View {
        VStack(spacing: 8) {
            Text(node.text)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(AppColors.textColor)
                .multilineTextAlignment(.center)
                .lineLimit(3)
            
            if !node.summary.isEmpty {
                Text(node.summary)
                    .font(.system(size: 11))
                    .foregroundColor(AppColors.textColor.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
            }
        }
        .padding(12)
        .frame(minWidth: NodeView.width, minHeight: NodeView.minHeight)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(AppColors.cardBackground)
                .shadow(color: AppColors.textColor.opacity(0.1), radius: 4, x: 0, y: 2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(
                    isSelected ? AppColors.primaryColor : AppColors.lightGray,
                    lineWidth: isSelected ? 3 : 1
                )
        )
    }
}

// MARK: - Map View
struct MapView: View {
    @ObservedObject var selection: SelectionHandler
    @ObservedObject var mesh: Mesh
    
    var body: some View {
        ZStack {
            EdgeMapView(edges: $mesh.links)
            NodeMapView(selection: selection, nodes: $mesh.nodes)
        }
    }
}

struct NodeMapView: View {
    @ObservedObject var selection: SelectionHandler
    @Binding var nodes: [Node]
    
    var body: some View {
        ZStack {
            ForEach(nodes, id: \.visualID) { node in
                NodeView(node: node, selection: selection)
                    .offset(x: node.position.x, y: node.position.y)
                    .onTapGesture {
                        selection.selectNode(node)
                    }
            }
        }
    }
}

struct EdgeMapView: View {
    @Binding var edges: [EdgeProxy]
    
    var body: some View {
        ZStack {
            ForEach(edges) { edge in
                EdgeView(edge: edge)
                    .stroke(AppColors.primaryColor.opacity(0.6), lineWidth: 2.0)
            }
        }
    }
}

// MARK: - Edge View
typealias AnimatablePoint = AnimatablePair<CGFloat, CGFloat>
typealias AnimatableCorners = AnimatablePair<AnimatablePoint, AnimatablePoint>

struct EdgeView: Shape {
    var startx: CGFloat = 0
    var starty: CGFloat = 0
    var endx: CGFloat = 0
    var endy: CGFloat = 0
    
    init(edge: EdgeProxy) {
        startx = edge.start.x
        starty = edge.start.y
        endx = edge.end.x
        endy = edge.end.y
    }
    
    func path(in rect: CGRect) -> Path {
        var linkPath = Path()
        linkPath.move(to: CGPoint(x: startx, y: starty).alignCenterInParent(rect.size))
        linkPath.addLine(to: CGPoint(x: endx, y: endy).alignCenterInParent(rect.size))
        return linkPath
    }
    
    var animatableData: AnimatableCorners {
        get {
            AnimatablePair(
                AnimatablePair(startx, starty),
                AnimatablePair(endx, endy)
            )
        }
        set {
            startx = newValue.first.first
            starty = newValue.first.second
            endx = newValue.second.first
            endy = newValue.second.second
        }
    }
}

// MARK: - Core Data Models (Keep existing Node, Edge, etc.)
typealias NodeID = UUID

struct Node: Identifiable {
    var id: NodeID = NodeID()
    var position: CGPoint = .zero
    var text: String = ""
    var summary: String = ""
    
    var visualID: String {
        return id.uuidString + "\(text.hashValue)" + "\(summary.hashValue)"
    }
}

extension Node {
    static func == (lhs: Node, rhs: Node) -> Bool {
        return lhs.id == rhs.id
    }
}

typealias EdgeID = UUID

struct Edge: Identifiable {
    var id = EdgeID()
    var start: NodeID
    var end: NodeID
}

struct EdgeProxy: Identifiable {
    var id: EdgeID
    var start: CGPoint
    var end: CGPoint
}

extension Edge {
    static func == (lhs: Edge, rhs: Edge) -> Bool {
        return lhs.start == rhs.start && lhs.end == rhs.end
    }
}

struct DragInfo {
    var id: NodeID
    var originalPosition: CGPoint
}

// MARK: - Selection Handler
class SelectionHandler: ObservableObject {
    @Published var draggingNodes: [DragInfo] = []
    @Published private(set) var selectedNodeIDs: [NodeID] = []
    @Published var editingText: String = ""
    
    func selectNode(_ node: Node) {
        selectedNodeIDs = [node.id]
        editingText = node.text
    }
    
    func isNodeSelected(_ node: Node) -> Bool {
        return selectedNodeIDs.contains(node.id)
    }
    
    func selectedNodes(in mesh: Mesh) -> [Node] {
        return selectedNodeIDs.compactMap { mesh.nodeWithID($0) }
    }
    
    func onlySelectedNode(in mesh: Mesh) -> Node? {
        let selectedNodes = self.selectedNodes(in: mesh)
        if selectedNodes.count == 1 {
            return selectedNodes.first
        }
        return nil
    }
    
    func startDragging(_ mesh: Mesh) {
        draggingNodes = selectedNodes(in: mesh)
            .map { DragInfo(id: $0.id, originalPosition: $0.position) }
    }
    
    func stopDragging(_ mesh: Mesh) {
        draggingNodes = []
    }
}

// MARK: - Mesh (Core Mind Map Logic)
class Mesh: ObservableObject, Identifiable {
    var id: String {
        rootNodeID.uuidString
    }
    
    let rootNodeID: NodeID
    @Published var nodes: [Node] = []
    
    var edges: [Edge] = [] {
        didSet {
            rebuildLinks()
        }
    }
    @Published var links: [EdgeProxy] = []
    
    init() {
        let root = Node(text: "Root", summary: "Main topic")
        rootNodeID = root.id
        addNode(root)
    }
    
    init(from mindMapNode: MindMapNode) {
        let root = Node(text: mindMapNode.topic, summary: mindMapNode.summary)
        rootNodeID = root.id
        addNode(root)
        buildMeshFromMindMapNode(mindMapNode, parentNode: root, depth: 0) // Add depth parameter
    }
    
    private func buildMeshFromMindMapNode(_ mindMapNode: MindMapNode, parentNode: Node, depth: Int = 0) {
        guard !mindMapNode.children.isEmpty else { return }
        
        let childCount = mindMapNode.children.count
        let baseRadius: CGFloat = depth == 0 ? 250 : 150 // Larger radius for first level
        let angleStep = 2 * CGFloat.pi / CGFloat(childCount)
        
        // Start from a random angle to avoid clustering
        let startAngle: CGFloat = depth == 0 ? 0 : CGFloat.random(in: 0...(2 * CGFloat.pi))
        
        for (index, childMindMapNode) in mindMapNode.children.enumerated() {
            let angle = startAngle + CGFloat(index) * angleStep
            let position = pointWithCenter(
                center: parentNode.position,
                radius: baseRadius + CGFloat(depth) * 50, // Increase radius with depth
                angle: angle
            )
            
            let childNode = Node(
                position: position,
                text: childMindMapNode.topic,
                summary: childMindMapNode.summary
            )
            
            addNode(childNode)
            connect(parentNode, to: childNode)
            
            // Recursively build children with increased depth
            buildMeshFromMindMapNode(childMindMapNode, parentNode: childNode, depth: depth + 1)
        }
        rebuildLinks()
    }
    
    func rebuildLinks() {
        links = edges.compactMap { edge in
            let snode = nodes.first { $0.id == edge.start }
            let enode = nodes.first { $0.id == edge.end }
            if let snode = snode, let enode = enode {
                return EdgeProxy(id: edge.id, start: snode.position, end: enode.position)
            }
            return nil
        }
    }
    
    func rootNode() -> Node {
        guard let root = nodes.first(where: { $0.id == rootNodeID }) else {
            fatalError("mesh is invalid - no root")
        }
        return root
    }
    
    func nodeWithID(_ nodeID: NodeID) -> Node? {
        return nodes.first { $0.id == nodeID }
    }
    
    func replace(_ node: Node, with replacement: Node) {
        var newSet = nodes.filter { $0.id != node.id }
        newSet.append(replacement)
        nodes = newSet
    }
}

// MARK: - Mesh Extensions
extension Mesh {
    func updateNodeText(_ srcNode: Node, string: String) {
        var newNode = srcNode
        newNode.text = string
        replace(srcNode, with: newNode)
    }
    
    func positionNode(_ node: Node, position: CGPoint) {
        var movedNode = node
        movedNode.position = position
        replace(node, with: movedNode)
        rebuildLinks()
    }
    
    func processNodeTranslation(_ translation: CGSize, nodes: [DragInfo]) {
        nodes.forEach { draginfo in
            if let node = nodeWithID(draginfo.id) {
                let nextPosition = draginfo.originalPosition.translatedBy(x: translation.width, y: translation.height)
                self.positionNode(node, position: nextPosition)
            }
        }
    }
    
    func addNode(_ node: Node) {
        nodes.append(node)
    }
    
    func connect(_ parent: Node, to child: Node) {
        let newedge = Edge(start: parent.id, end: child.id)
        let exists = edges.contains { edge in
            return newedge == edge
        }
        
        guard exists == false else { return }
        edges.append(newedge)
    }
    
    @discardableResult
    func addChild(_ parent: Node, at point: CGPoint? = nil) -> Node {
        let target = point ?? positionForNewChild(parent, length: 150)
        let child = Node(position: target, text: "New Node", summary: "Add your Feynman explanation here")
        addNode(child)
        connect(parent, to: child)
        rebuildLinks()
        return child
    }
    
    func positionForNewChild(_ parent: Node, length: CGFloat) -> CGPoint {
        let childEdges = edges.filter { $0.start == parent.id }
        let childCount = childEdges.count
        
        if let grandparentEdge = edges.first(where: { $0.end == parent.id }),
           let grandparent = nodeWithID(grandparentEdge.start) {
            let baseAngle = angleFrom(start: grandparent.position, end: parent.position)
            let childBasedAngle = positionForChildAtIndex(childCount, baseAngle: baseAngle)
            let newpoint = pointWithCenter(center: parent.position, radius: length, angle: childBasedAngle)
            return newpoint
        }
        
        // Better positioning for children of root - spread them evenly in a circle
        let angle = CGFloat(childCount) * (2 * CGFloat.pi / 8) // Assume max 8 children for better spacing
        return pointWithCenter(center: parent.position, radius: length, angle: angle)
    }
    
    func positionForChildAtIndex(_ index: Int, baseAngle: CGFloat) -> CGFloat {
        let jitter = CGFloat.random(in: -CGFloat.pi/16...CGFloat.pi/16) // Reduced jitter
        guard index > 0 else { return baseAngle + jitter }
        
        // Better child positioning - alternate left and right
        let level = (index + 1) / 2
        let polarity: CGFloat = index % 2 == 0 ? -1.0 : 1.0
        let delta = CGFloat.pi/4.0 + jitter // Wider angle spread
        
        return baseAngle + polarity * delta * CGFloat(level)
    }
    
    func optimizeLayout() {
        guard let root = nodeWithID(rootNodeID) else { return }
        repositionChildren(of: root, depth: 0)
        rebuildLinks()
    }
    
    private func repositionChildren(of parent: Node, depth: Int) {
        let childEdges = edges.filter { $0.start == parent.id }
        let children = childEdges.compactMap { edge in nodeWithID(edge.end) }
        
        guard !children.isEmpty else { return }
        
        let childCount = children.count
        let baseRadius: CGFloat = depth == 0 ? 300 : 180 // Larger spacing
        let angleStep = 2 * CGFloat.pi / CGFloat(childCount)
        let startAngle: CGFloat = depth == 0 ? -CGFloat.pi/2 : CGFloat.random(in: 0...(2 * CGFloat.pi))
        
        for (index, child) in children.enumerated() {
            let angle = startAngle + CGFloat(index) * angleStep
            let newPosition = pointWithCenter(
                center: parent.position,
                radius: baseRadius,
                angle: angle
            )
            
            positionNode(child, position: newPosition)
            repositionChildren(of: child, depth: depth + 1)
        }
    }
    
    func pointWithCenter(center: CGPoint, radius: CGFloat, angle: CGFloat) -> CGPoint {
        let deltax = radius * cos(angle)
        let deltay = radius * sin(angle)
        return CGPoint(x: center.x + deltax, y: center.y + deltay)
    }
    
    func angleFrom(start: CGPoint, end: CGPoint) -> CGFloat {
        var deltax = end.x - start.x
        let deltay = end.y - start.y
        if abs(deltax) < 0.001 {
            deltax = 0.001
        }
        let angle = atan(deltay / abs(deltax))
        return deltax > 0 ? angle : CGFloat.pi - angle
    }
}

// MARK: - CGPoint Extensions
extension CGPoint {
    func translatedBy(x: CGFloat, y: CGFloat) -> CGPoint {
        return CGPoint(x: self.x + x, y: self.y + y)
    }
    
    func alignCenterInParent(_ parent: CGSize) -> CGPoint {
        let x = parent.width/2 + self.x
        let y = parent.height/2 + self.y
        return CGPoint(x: x, y: y)
    }
    
    func scaledFrom(_ factor: CGFloat) -> CGPoint {
        return CGPoint(x: self.x * factor, y: self.y * factor)
    }
}

extension CGSize {
    func scaledDownTo(_ factor: CGFloat) -> CGSize {
        return CGSize(width: width/factor, height: height/factor)
    }
    
    var length: CGFloat {
        return sqrt(pow(width, 2) + pow(height, 2))
    }
    
    var inverted: CGSize {
        return CGSize(width: -width, height: -height)
    }
}

extension Mesh {
    func toMindMapNode() -> MindMapNode {
        let root = rootNode()
        return buildMindMapNode(from: root)
    }
    
    private func buildMindMapNode(from node: Node) -> MindMapNode {
        let childEdges = edges.filter { $0.start == node.id }
        let children = childEdges.compactMap { edge in
            nodeWithID(edge.end)
        }.map { childNode in
            buildMindMapNode(from: childNode)
        }
        
        return MindMapNode(
            topic: node.text,
            summary: node.summary,
            children: children
        )
    }
}
