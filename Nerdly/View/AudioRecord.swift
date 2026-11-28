//
//  AudioRecord.swift
//  Nerdly
//
//  Created by Fort on 21/05/2025.
//

// MARK: - Audio Manager
import AVFoundation
import Foundation

class RecordAudioManager: NSObject, ObservableObject {
    private var audioRecorder: AVAudioRecorder?
    private var recordingSession: AVAudioSession?
    private var audioPlayer: AVAudioPlayer?
    
    @Published var isRecording = false
    @Published var isPlaying = false
    @Published var recordingTime: TimeInterval = 0
    @Published var hasPermission = false
    
    private var recordingTimer: Timer?
    var recordingURL: URL?
    
    override init() {
        super.init()
        setupRecordingSession()
    }
    
    func setupRecordingSession() {
        recordingSession = AVAudioSession.sharedInstance()
        
        do {
            try recordingSession?.setCategory(.playAndRecord, mode: .default)
            try recordingSession?.setActive(true)
            
            recordingSession?.requestRecordPermission { [weak self] allowed in
                DispatchQueue.main.async {
                    self?.hasPermission = allowed
                }
            }
        } catch {
            print("Failed to set up recording session: \(error)")
        }
    }
    
    func startRecording() {
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let audioFilename = documentsPath.appendingPathComponent("recording_\(Date().timeIntervalSince1970).m4a")
        
        let settings = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 12000,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]
        
        do {
            audioRecorder = try AVAudioRecorder(url: audioFilename, settings: settings)
            audioRecorder?.delegate = self
            audioRecorder?.record()
            
            recordingURL = audioFilename
            isRecording = true
            recordingTime = 0
            
            recordingTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                self?.recordingTime += 0.1
            }
            
        } catch {
            print("Could not start recording: \(error)")
        }
    }
    
    func stopRecording() {
        audioRecorder?.stop()
        recordingTimer?.invalidate()
        recordingTimer = nil
        isRecording = false
    }
    
    func playRecording() {
        guard let url = recordingURL else { return }
        
        do {
            audioPlayer = try AVAudioPlayer(contentsOf: url)
            audioPlayer?.delegate = self
            audioPlayer?.play()
            isPlaying = true
        } catch {
            print("Could not play recording: \(error)")
        }
    }
    
    func stopPlaying() {
        audioPlayer?.stop()
        isPlaying = false
    }
    
    func getRecordingData() -> Data? {
        guard let url = recordingURL else { return nil }
        return try? Data(contentsOf: url)
    }
    
    func getRecordingURL() -> URL? {
        return recordingURL
    }
    
    func deleteRecording() {
        guard let url = recordingURL else { return }
        try? FileManager.default.removeItem(at: url)
        recordingURL = nil
        recordingTime = 0
    }
}

// MARK: - AVAudioRecorderDelegate
extension RecordAudioManager: AVAudioRecorderDelegate {
    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        if !flag {
            print("Recording failed")
        }
    }
}

// MARK: - AVAudioPlayerDelegate
extension RecordAudioManager: AVAudioPlayerDelegate {
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        isPlaying = false
    }
}

// MARK: - API Service for Backend Communication
class NerdlyAPIService: ObservableObject {
    /// Audio -> timestamped transcript (apps-api /nerdly/transcribe, ElevenLabs speech-to-text).
    func transcribeAudio(audioData: Data, filename: String) async throws -> TranscriptionResponse {
        let data = try await AppsAPI.upload("nerdly/transcribe", field: "file", filename: filename, mimeType: "audio/m4a", data: audioData)
        return try JSONDecoder().decode(TranscriptionResponse.self, from: data)
    }
}

// MARK: - Data Models
struct TranscriptionResponse: Codable {
    let transcript: DeepgramResponse
}

struct DeepgramResponse: Codable {
    let results: DeepgramResults
}

struct DeepgramResults: Codable {
    let channels: [DeepgramChannel]
}

struct DeepgramChannel: Codable {
    let alternatives: [DeepgramAlternative]
}

struct DeepgramAlternative: Codable {
    let transcript: String
    let confidence: Double?
    let words: [DeepgramWord]?
    let paragraphs: DeepgramParagraphs?
}

enum APIError: Error {
    case invalidResponse
    case noData
    case transcriptionFailed
}

// MARK: - Audio Recording View
import SwiftUI

struct AudioRecordingView: View {
    @StateObject private var audioManager = RecordAudioManager()
    @StateObject private var apiService = NerdlyAPIService()
    
    let noteService: NoteService
    let userId: UUID // Add userId parameter
    let folderId: UUID? // Add optional folderId
    let onCancel: () -> Void
    let onSave: (UUID) -> Void // Changed to pass noteId
    
    @State var title = ""
    @State private var isProcessing = false
    @State private var transcriptionText = ""
    @State private var transcriptionResponse: TranscriptionResponse?
    @State private var showingError = false
    @State private var errorMessage = ""
    @State var tags = ""
    @State private var showingProcessingView = false
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Button("Cancel") {
                    audioManager.stopRecording()
                    audioManager.deleteRecording()
                    onCancel()
                }
                .foregroundColor(AppColors.primaryColor)
                
                Spacer()
                
                Text("Record Audio Note")
                    .font(.system(size: 18, weight: .semibold))
                
                Spacer()
                
                Button("Process") {
                    showProcessingView()
                }
                .foregroundColor(AppColors.primaryColor)
                .disabled(title.isEmpty || transcriptionText.isEmpty || isProcessing)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .background(Color.white)
            
            ScrollView {
                VStack(spacing: 24) {
                    // Recording Controls
                    VStack(spacing: 20) {
                        if !audioManager.hasPermission {
                            Text("Please enable microphone access in Settings")
                                .foregroundColor(.red)
                                .multilineTextAlignment(.center)
                        } else {
                            // Recording Button
                            Button(action: {
                                if audioManager.isRecording {
                                    audioManager.stopRecording()
                                    processRecording()
                                } else {
                                    audioManager.startRecording()
                                }
                            }) {
                                ZStack {
                                    Circle()
                                        .fill(audioManager.isRecording ? Color.red : AppColors.primaryColor)
                                        .frame(width: 80, height: 80)
                                    
                                    Image(systemName: audioManager.isRecording ? "stop.fill" : "mic.fill")
                                        .font(.system(size: 32))
                                        .foregroundColor(.white)
                                }
                            }
                            .disabled(isProcessing)
                            
                            // Recording Time
                            if audioManager.isRecording {
                                Text(formatTime(audioManager.recordingTime))
                                    .font(.system(size: 20, weight: .medium))
                                    .foregroundColor(AppColors.textColor)
                            }
                            
                            // Playback Controls
                            if audioManager.recordingURL != nil && !audioManager.isRecording {
                                HStack(spacing: 20) {
                                    Button(action: {
                                        if audioManager.isPlaying {
                                            audioManager.stopPlaying()
                                        } else {
                                            audioManager.playRecording()
                                        }
                                    }) {
                                        Image(systemName: audioManager.isPlaying ? "pause.fill" : "play.fill")
                                            .font(.system(size: 20))
                                            .foregroundColor(AppColors.primaryColor)
                                    }
                                    
                                    Button(action: {
                                        audioManager.deleteRecording()
                                        transcriptionText = ""
                                        transcriptionResponse = nil
                                    }) {
                                        Image(systemName: "trash.fill")
                                            .font(.system(size: 20))
                                            .foregroundColor(.red)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 20)
                    
                    // Processing Indicator
                    if isProcessing {
                        VStack(spacing: 12) {
                            ProgressView()
                                .scaleEffect(1.2)
                            Text("Processing your recording...")
                                .font(.system(size: 16))
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 20)
                    }
                    
                    // Form Fields
                    if !transcriptionText.isEmpty {
                        VStack(spacing: 20) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Title")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(AppColors.textColor)
                                
                                TextField("Enter note title...", text: $title)
                                    .padding(12)
                                    .background(AppColors.lightGray)
                                    .cornerRadius(10)
                            }
                            
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Transcription Preview")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(AppColors.textColor)
                                
                                Text(transcriptionText)
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
                                    .padding(12)
                                    .background(AppColors.lightGray)
                                    .cornerRadius(10)
                                    .frame(maxHeight: 150)
                            }
                            
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Tags (comma separated)")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(AppColors.textColor)
                                
                                TextField("e.g., Lecture, Biology, Notes", text: $tags)
                                    .padding(12)
                                    .background(AppColors.lightGray)
                                    .cornerRadius(10)
                            }
                            
                            // AI Processing Info
                            VStack(spacing: 12) {
                                HStack {
                                    Image(systemName: "brain.head.profile")
                                        .foregroundColor(AppColors.primaryColor)
                                    Text("AI-Powered Processing")
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundColor(AppColors.textColor)
                                    Spacer()
                                }
                                
                                Text("Your recording will be processed using the Feynman Technique to create structured, simplified learning notes with key concepts, examples, and connections.")
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
                                    .multilineTextAlignment(.leading)
                            }
                            .padding(16)
                            .background(Color.blue.opacity(0.1))
                            .cornerRadius(10)
                        }
                    }
                }
                .padding(.horizontal, 24)
            }
        }
        .background(AppColors.thirdColor)
        .alert("Error", isPresented: $showingError) {
            Button("OK") { }
        } message: {
            Text(errorMessage)
        }
        .fullScreenCover(isPresented: $showingProcessingView) {
            if let response = transcriptionResponse {
                NoteProcessingView(
                    request: createProcessingRequest(with: response),
                    userId: userId,
                    onComplete: { noteId in
                        showingProcessingView = false
                        audioManager.deleteRecording()
                        onSave(noteId)
                    },
                    onCancel: {
                        showingProcessingView = false
                    }
                )
            }
        }
    }
    
    private func processRecording() {
        guard let audioData = audioManager.getRecordingData() else { return }
        
        isProcessing = true
        
        Task {
            do {
                let response = try await apiService.transcribeAudio(
                    audioData: audioData,
                    filename: "recording.m4a"
                )
                
                await MainActor.run {
                    transcriptionResponse = response
                    if let firstAlternative = response.transcript.results.channels.first?.alternatives.first {
                        transcriptionText = firstAlternative.transcript
                    }
                    isProcessing = false
                }
            } catch {
                await MainActor.run {
                    isProcessing = false
                    errorMessage = "Failed to transcribe audio: \(error.localizedDescription)"
                    showingError = true
                }
            }
        }
    }
    
    private func showProcessingView() {
        guard transcriptionResponse != nil else {
            errorMessage = "Please record and transcribe audio first"
            showingError = true
            return
        }
        showingProcessingView = true
    }
    
    private func createProcessingRequest(with response: TranscriptionResponse) -> NoteProcessingRequest {
        let tagArray = tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        
        return NoteProcessingRequest(
            title: title,
            originalContent: transcriptionText,
            noteType: .audio,
            tags: tagArray,
            iconName: "waveform",
            colorHex: "#007AFF",
            sourceUrl: audioManager.getRecordingURL()?.absoluteString,
            transcriptData: response.transcript,
            folderId: folderId
        )
    }
    
    private func formatTime(_ time: TimeInterval) -> String {
        let minutes = Int(time) / 60
        let seconds = Int(time) % 60
        return String(format: "%02d:%02d", minutes, seconds)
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
}

// MARK: - Updated Audio Upload View
struct AudioUploadView: View {
    let noteService: NoteService
    let userId: UUID // Add userId parameter
    let folderId: UUID? // Add optional folderId
    let onCancel: () -> Void
    let onSave: (UUID) -> Void // Changed to pass noteId
    
    @StateObject private var apiService = NerdlyAPIService()
    @State var title = ""
    @State private var transcriptionText = ""
    @State private var transcriptionResponse: TranscriptionResponse?
    @State var tags = ""
    @State private var isProcessing = false
    @State private var showingFilePicker = false
    @State private var showingError = false
    @State private var errorMessage = ""
    @State private var selectedFileURL: URL?
    @State private var uploadProgress: Double = 0
    @State private var showingProcessingView = false
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Button("Cancel") {
                    onCancel()
                }
                .foregroundColor(AppColors.primaryColor)
                
                Spacer()
                
                Text("Upload Audio")
                    .font(.system(size: 18, weight: .semibold))
                
                Spacer()
                
                Button("Process") {
                    showProcessingView()
                }
                .foregroundColor(AppColors.primaryColor)
                .disabled(title.isEmpty || transcriptionText.isEmpty || isProcessing)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .background(Color.white)
            
            ScrollView {
                VStack(spacing: 24) {
                    // File Selection
                    VStack(spacing: 16) {
                        Button(action: {
                            showingFilePicker = true
                        }) {
                            VStack(spacing: 12) {
                                Image(systemName: "cloud.arrow.up.fill")
                                    .font(.system(size: 40))
                                    .foregroundColor(AppColors.primaryColor)
                                
                                Text("Select Audio File")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundColor(AppColors.textColor)
                                
                                Text("Supported formats: MP3, M4A, WAV, FLAC")
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 40)
                            .background(Color.white)
                            .cornerRadius(12)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(AppColors.primaryColor.opacity(0.3), style: StrokeStyle(lineWidth: 2, dash: [8]))
                            )
                        }
                        .disabled(isProcessing)
                        
                        if let fileURL = selectedFileURL {
                            HStack {
                                Image(systemName: "music.note")
                                    .foregroundColor(AppColors.primaryColor)
                                
                                Text(fileURL.lastPathComponent)
                                    .font(.system(size: 14))
                                    .foregroundColor(AppColors.textColor)
                                
                                Spacer()
                                
                                Button(action: {
                                    selectedFileURL = nil
                                    transcriptionText = ""
                                    transcriptionResponse = nil
                                }) {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(.red)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(AppColors.lightGray)
                            .cornerRadius(8)
                        }
                    }
                    .padding(.vertical, 20)
                    
                    // Processing Indicator
                    if isProcessing {
                        VStack(spacing: 12) {
                            ProgressView(value: uploadProgress)
                                .progressViewStyle(LinearProgressViewStyle(tint: AppColors.primaryColor))
                            
                            Text("Processing audio file...")
                                .font(.system(size: 16))
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 20)
                    }
                    
                    // Form Fields
                    if !transcriptionText.isEmpty {
                        VStack(spacing: 20) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Title")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(AppColors.textColor)
                                
                                TextField("Enter note title...", text: $title)
                                    .padding(12)
                                    .background(AppColors.lightGray)
                                    .cornerRadius(10)
                            }
                            
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Transcription Preview")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(AppColors.textColor)
                                
                                Text(transcriptionText)
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
                                    .padding(12)
                                    .background(AppColors.lightGray)
                                    .cornerRadius(10)
                                    .frame(maxHeight: 150)
                            }
                            
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Tags (comma separated)")
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(AppColors.textColor)
                                
                                TextField("e.g., Lecture, Biology, Notes", text: $tags)
                                    .padding(12)
                                    .background(AppColors.lightGray)
                                    .cornerRadius(10)
                            }
                            
                            // AI Processing Info
                            VStack(spacing: 12) {
                                HStack {
                                    Image(systemName: "brain.head.profile")
                                        .foregroundColor(AppColors.primaryColor)
                                    Text("AI-Powered Processing")
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundColor(AppColors.textColor)
                                    Spacer()
                                }
                                
                                Text("Your audio will be processed using the Feynman Technique to create structured, simplified learning notes with key concepts, examples, and connections.")
                                    .font(.system(size: 14))
                                    .foregroundColor(.secondary)
                                    .multilineTextAlignment(.leading)
                            }
                            .padding(16)
                            .background(Color.blue.opacity(0.1))
                            .cornerRadius(10)
                        }
                    }
                }
                .padding(.horizontal, 24)
            }
        }
        .background(AppColors.thirdColor)
        .fileImporter(
            isPresented: $showingFilePicker,
            allowedContentTypes: [.audio],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let files):
                if let file = files.first {
                    selectedFileURL = file
                    processAudioFile(file)
                }
            case .failure(let error):
                errorMessage = "Failed to select file: \(error.localizedDescription)"
                showingError = true
            }
        }
        .alert("Error", isPresented: $showingError) {
            Button("OK") { }
        } message: {
            Text(errorMessage)
        }
        .fullScreenCover(isPresented: $showingProcessingView) {
            if let response = transcriptionResponse {
                NoteProcessingView(
                    request: createProcessingRequest(with: response),
                    userId: userId,
                    onComplete: { noteId in
                        showingProcessingView = false
                        onSave(noteId)
                    },
                    onCancel: {
                        showingProcessingView = false
                    }
                )
            }
        }
    }
    
    private func processAudioFile(_ url: URL) {
        // Check file size (limit to 25MB)
        guard let fileSize = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              fileSize < 25 * 1024 * 1024 else {
            errorMessage = "File size must be less than 25MB"
            showingError = true
            return
        }
        
        guard url.startAccessingSecurityScopedResource() else {
            errorMessage = "Unable to access selected file"
            showingError = true
            return
        }
        
        defer { url.stopAccessingSecurityScopedResource() }
        
        guard let audioData = try? Data(contentsOf: url) else {
            errorMessage = "Unable to read audio file"
            showingError = true
            return
        }
        
        isProcessing = true
        uploadProgress = 0
        
        Task {
            do {
                // Simulate upload progress
                for i in 1...10 {
                    await MainActor.run {
                        uploadProgress = Double(i) / 10.0
                    }
                    try await Task.sleep(nanoseconds: 100_000_000) // 0.1 second
                }
                
                let response = try await apiService.transcribeAudio(
                    audioData: audioData,
                    filename: url.lastPathComponent
                )
                
                await MainActor.run {
                    transcriptionResponse = response
                    if let firstAlternative = response.transcript.results.channels.first?.alternatives.first {
                        transcriptionText = firstAlternative.transcript
                    }
                    isProcessing = false
                    uploadProgress = 1.0
                }
            } catch {
                await MainActor.run {
                    isProcessing = false
                    uploadProgress = 0
                    errorMessage = "Failed to process audio: \(error.localizedDescription)"
                    showingError = true
                }
            }
        }
    }
    
    private func showProcessingView() {
        guard transcriptionResponse != nil else {
            errorMessage = "Please upload and transcribe audio first"
            showingError = true
            return
        }
        showingProcessingView = true
    }
    
    private func createProcessingRequest(with response: TranscriptionResponse) -> NoteProcessingRequest {
        let tagArray = tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        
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
        
        return NoteProcessingRequest(
            title: title,
            originalContent: transcriptionText,
            noteType: .audio,
            tags: tagArray,
            iconName: "waveform",
            colorHex: "#007AFF",
            sourceUrl: selectedFileURL?.absoluteString,
            transcriptData: response.transcript,
            folderId: folderId
        )
    }
}

// MARK: - Audio Upload View
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Updated CreateNoteForm to handle audio types
// Add this to your existing CreateNoteForm

extension CreateNoteForm {
    @ViewBuilder
    private var noteTypeSpecificContent: some View {
        switch noteType {
        case .audio:
            // This will be replaced by AudioRecordingView or AudioUploadView
            // depending on which option was selected
            EmptyView()
        default:
            // Your existing form content
            ScrollView {
                VStack(spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Title")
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
        }
    }
}
