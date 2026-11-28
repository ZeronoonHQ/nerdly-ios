//
//  CallManager.swift
//  Nerdly
//
//  Created by Fort on 16/05/2025.
//

import SwiftUI
import Vapi
import Combine

class CallManager: ObservableObject {
    
    @Published var latestTranscript: String = "Hey there, what would you like to do today?"
    @Published var callState: CallState = .ended
    //    @Published var currentSession: Session?
    //    @Published var currentOutloud: Outloud?
    @Published var transcriptChunks: [String] = []
    
    private let profileStore: ProfileStore
    
    enum CallState {
        case started, loading, ended
    }
    
    var callStateText: String {
        switch callState {
        case .started: return "Outloud in Progress"
        case .loading: return "Connecting..."
        case .ended: return "Outloud Off"
        }
    }
    
    var callStateColor: Color {
        switch callState {
        case .started: return .green.opacity(0.8)
        case .loading: return .orange.opacity(0.8)
        case .ended: return .gray.opacity(0.8)
        }
    }
    
    var buttonText: String {
        callState == .loading ? "Loading..." : (callState == .ended ? "Start Outloud" : "End Outcloud")
    }
    
    var buttonColor: Color {
        callState == .loading ? .gray : (callState == .ended ? .green : .red)
    }
    
    // Vapi properties
    var vapiEvents = [Vapi.Event]()
    private var cancellables = Set<AnyCancellable>()
    let vapi: Vapi
    
    
    
    
    // User properties
    
    var userId: UUID {
        profileStore.profile?.id ?? UUID()
    }
    
    
    init(profileStore: ProfileStore = .shared) {
        self.profileStore = profileStore
        vapi = Vapi(
            publicKey: AppConfig.vapiPublicKey
        )
    }
    
    func setupVapi() {
        vapi.eventPublisher
            .sink { [weak self] event in
                guard let self = self else { return }
                
                self.vapiEvents.append(event)
                
                switch event {
                case .callDidStart:
                    self.callState = .started
                    
                    // Create a new session when call starts
                    Task {
//                        await self.handleCallStarted()
                    }
                    
                case .callDidEnd:
                    self.callState = .ended
                    
                    // Finalize the session when call ends
                    Task {
//                        await self.handleCallEnded()
                    }
                    
                case .transcript(let transcript):
                    print("Transcript: \(transcript.transcript)")
                    
                    // Update UI with latest transcript
                    DispatchQueue.main.async {
                        self.latestTranscript = transcript.transcript
                        
                        // Add to transcript chunks and store in Supabase
                        if !transcript.transcript.isEmpty {
                            self.transcriptChunks.append(transcript.transcript)
                            
                            Task {
//                                await self.saveTranscriptChunk(content: transcript.transcript)
                            }
                        }
                    }
                    
                    // Handle other event types
                case .speechUpdate, .conversationUpdate, .functionCall, .hang,
                        .metadata, .statusUpdate, .modelOutput,
                        .userInterrupted, .voiceInput:
                    print(event)
                    
                case .error(let error):
                    print("Error: \(error)")
                }
            }
            .store(in: &cancellables)
    }
    
    @MainActor
    func handleCallAction() async {
        if callState == .ended {
            await startCall()
        } else {
            endCall()
        }
    }
    
    @MainActor
    func startCall() async {
        callState = .loading
        
        do {
            try await vapi.start(assistantId: AppConfig.vapiAssistantID)
        } catch {
            print("Error starting call: \(error)")
            callState = .ended
        }
    }
    
    func endCall() {
        vapi.stop()
    }
    
}
    
    // MARK: - Session Management
    
//    private func handleCallStarted() async {
//        do {
//            // Check if there's an active Outloud to continue
//            if let activeOutloud = try await SupabaseManager.shared.findActiveOutloud(userId: userId) {
//                // Continue with existing Outloud
//                print("Found active Outloud: \(activeOutloud.title)")
//                
//                // Create a new session linked to the existing Outloud
//                let newSession = try await SupabaseManager.shared.createSession(
//                    userId: userId,
//                    title: "Continuation: \(activeOutloud.title)"
//                )
//                
//                DispatchQueue.main.async {
//                    self.currentSession = newSession
//                    self.currentOutloud = activeOutloud
//                }
//            } else {
//                // Create a new session with a default title (can be updated later)
//                let defaultTitle = "Session \(Date().formatted(.dateTime.month().day().hour().minute()))"
//                let newSession = try await SupabaseManager.shared.createSession(
//                    userId: userId,
//                    title: defaultTitle
//                )
//                
//                // Create a new Outloud note for this session
//                let newOutloud = try await SupabaseManager.shared.createOutloud(
//                    userId: userId,
//                    sessionId: newSession.id,
//                    title: defaultTitle
//                )
//                
//                DispatchQueue.main.async {
//                    self.currentSession = newSession
//                    self.currentOutloud = newOutloud
//                    self.transcriptChunks = []
//                }
//            }
//        } catch {
//            print("Error creating session: \(error)")
//        }
//    }
    
//    private func handleCallEnded() async {
//        guard let sessionId = currentSession?.id else {
//            print("No active session to finalize")
//            return
//        }
//        
//        do {
//            // Finalize the session with end time and duration
//            try await SupabaseManager.shared.finalizeSession(
//                sessionId: sessionId,
//                endTime: Date()
//            )
//            
//            // Get the full transcript
//            let fullTranscript = try await SupabaseManager.shared.getFullTranscript(sessionId: sessionId)
//            
//            // Generate and save summary if transcript is not empty
//            if !fullTranscript.isEmpty {
//                
//                // Update Outloud note with the transcript content
//                if let outloudId = currentOutloud?.id {
//                    // Get existing content and append new content
//                    
//                    var existingOutloud = try await SupabaseManager.shared.getOutloud(id: outloudId)
//                    let updatedContent = ((existingOutloud.content?.isEmpty) != nil) ?
//                        fullTranscript :
//                    (existingOutloud.content ?? "") + "\n\n" + fullTranscript
//                    
//                    try await SupabaseManager.shared.updateOutloud(
//                        id: outloudId,
//                        content: updatedContent
//                    )
//                    
//                    try await SupabaseManager.shared.generateAndSaveSummary(
//                        sessionId: sessionId, outloudId: outloudId,
//                        transcriptText: fullTranscript
//                    )
//                }
//            }
//            // Reset session state
//            DispatchQueue.main.async {
//                self.currentSession = nil
//                // Keep currentOutloud reference for potential continued sessions
//            }
//        } catch {
//            print("Error finalizing session: \(error)")
//        }
//    }
    
//    private func saveTranscriptChunk(content: String) async {
//        guard let sessionId = currentSession?.id else {
//            print("No active session for saving transcript")
//            return
//        }
//        
//        do {
//            try await SupabaseManager.shared.saveTranscriptChunk(
//                sessionId: sessionId,
//                content: content
//            )
//        } catch {
//            print("Error saving transcript chunk: \(error)")
//        }
//    }
    
    // MARK: - Outloud Management
    
//    func updateOutloudTitle(title: String) async {
//        guard let outloudId = currentOutloud?.id else { return }
//        
//        do {
//            try await SupabaseManager.shared.updateOutloud(
//                id: outloudId,
//                title: title
//            )
            
            // Also update session title for consistency
//            if let sessionId = currentSession?.id {
//                try await SupabaseManager.shared.updateSessionTitle(
//                    sessionId: sessionId,
//                    title: title
//                )
//            }
//        } catch {
//            print("Error updating Outloud title: \(error)")
//        }
//    }
//}

// Extension to add a method that's referenced but not defined in the main class
//extension SupabaseManager {
//    func updateSessionTitle(sessionId: UUID, title: String) async throws {
//        try await supabase.database
//            .from("sessions")
//            .update(["title": title])
//            .eq("id", value: sessionId.uuidString)
//            .execute()
//    }
//}

