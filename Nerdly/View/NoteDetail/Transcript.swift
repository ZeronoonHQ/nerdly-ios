//
//  Transcript.swift
//  Nerdly
//
//  Created by Fort on 18/05/2025.
//

import Foundation
import Supabase
import SwiftUI

class TranscriptManager: ObservableObject {
    @Published var transcriptEntries: [TranscriptEntry] = []
    @Published var isLoading: Bool = false
    @Published var errorMessage: String? = nil
    
    private let supabase = SupabaseManager.shared.client
    
    func fetchTranscript(for noteId: UUID) {
        isLoading = true
        errorMessage = nil
        
        Task {
            do {
                let query = supabase
                    .from("transcript_entries")
                    .select()
                    .eq("note_id", value: noteId.uuidString)
                    .order("entry_order", ascending: true)
                
                let entries: [TranscriptEntryResponse] = try await query.execute().value
                
                // Map the API response to our domain model
                let mappedEntries = entries.map { entry in
                    TranscriptEntry(
                        id: entry.id,
                        timestamp: formatTimestamp(seconds: entry.timestamp_seconds) ?? entry.timestamp_text ?? "00:00",
                        timestampSeconds: entry.timestamp_seconds,
                        speaker: entry.speaker ?? "Unknown",
                        text: entry.text_content
                    )
                }
                
                // Update on main thread
                await MainActor.run {
                    self.transcriptEntries = mappedEntries
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = "Failed to load transcript: \(error.localizedDescription)"
                    self.isLoading = false
                }
                print("Error fetching transcript: \(error)")
            }
        }
    }
    
    private func formatTimestamp(seconds: Double?) -> String? {
        guard let seconds = seconds else { return nil }
        
        let minutes = Int(seconds) / 60
        let remainingSeconds = Int(seconds) % 60
        return String(format: "%02d:%02d", minutes, remainingSeconds)
    }
}

// Response model matching the Supabase table structure
struct TranscriptEntryResponse: Codable {
    let id: UUID
    let note_id: UUID
    let timestamp_text: String?
    let timestamp_seconds: Double?
    let speaker: String?
    let text_content: String
    let entry_order: Int?
    let created_at: String?
}

// Updated domain model with additional fields
struct TranscriptEntry: Identifiable {
    let id: UUID
    let timestamp: String
    let timestampSeconds: Double?
    let speaker: String
    let text: String
}


struct TranscriptTabView: View {
    @ObservedObject var audioManager: AudioManager
    @StateObject private var transcriptManager = TranscriptManager()
    
    let noteId: UUID
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            audioPlayerSection
            transcriptSection
        }
        .onAppear {
            // Fetch transcript data when view appears
            transcriptManager.fetchTranscript(for: noteId)
        }
    }
    
    private var audioPlayerSection: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("Original Audio")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(AppColors.textColor)
                
                Spacer()
                
                Text(formatTime(audioManager.duration))
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
            }
            
            // Audio player
            HStack(spacing: 16) {
                if audioManager.isLoading {
                    ProgressView()
                        .frame(width: 50, height: 50)
                } else {
                    Button(action: {
                        audioManager.togglePlayback()
                    }) {
                        Image(systemName: audioManager.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 22))
                            .foregroundColor(.white)
                            .frame(width: 50, height: 50)
                            .background(AppColors.primaryColor)
                            .cornerRadius(25)
                    }
                }
                
                VStack(alignment: .leading, spacing: 8) {
                    // Progress bar
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(Color.gray.opacity(0.2))
                            .frame(height: 4)
                            .cornerRadius(2)
                        
                        GeometryReader { geometry in
                            Rectangle()
                                .fill(AppColors.primaryColor)
                                .frame(width: progressWidth(for: geometry.size.width), height: 4)
                                .cornerRadius(2)
                        }
                        .frame(height: 4)
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onEnded { value in
                                    seekToPosition(value.location.x, totalWidth: value.startLocation.x + value.translation.width)
                                }
                        )
                    }
                    
                    // Timestamps
                    HStack {
                        Text(formatTime(audioManager.currentTime))
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                        
                        Spacer()
                        
                        Text(formatTime(audioManager.duration))
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                }
                
                if let error = audioManager.errorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.red)
                }
            }
            .padding(16)
            .background(Color.white)
            .cornerRadius(16)
            .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
        }
    }
    
    private var transcriptSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Full Transcript")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(AppColors.textColor)
            
            if transcriptManager.isLoading {
                HStack {
                    Spacer()
                    ProgressView()
                        .padding()
                    Spacer()
                }
            } else if let error = transcriptManager.errorMessage {
                Text(error)
                    .foregroundColor(.red)
                    .padding()
            } else if transcriptManager.transcriptEntries.isEmpty {
                Text("No transcript available")
                    .foregroundColor(.secondary)
                    .padding()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        ForEach(transcriptManager.transcriptEntries) { entry in
                            transcriptEntryView(entry: entry)
                        }
                    }
                }
            }
        }
    }
    
    private func transcriptEntryView(entry: TranscriptEntry) -> some View {
        HStack(alignment: .top, spacing: 12) {
            // Timestamp button
            Button(action: {
                if let timestampSeconds = entry.timestampSeconds {
                    audioManager.seek(to: timestampSeconds)
                }
            }) {
                Text(entry.timestamp)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(AppColors.primaryColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(AppColors.primaryColor.opacity(0.1))
                    .cornerRadius(6)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                // Speaker
                Text(entry.speaker)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(AppColors.primaryColor)
                
                // Text
                Text(entry.text)
                    .font(.system(size: 16))
                    .foregroundColor(AppColors.textColor)
                    .lineSpacing(4)
            }
        }
        .padding(14)
        .background(Color.white)
        .cornerRadius(12)
        .shadow(color: Color.black.opacity(0.05), radius: 3, x: 0, y: 1)
    }
    
    // Helper functions
    private func progressWidth(for totalWidth: CGFloat) -> CGFloat {
        guard audioManager.duration > 0 else { return 0 }
        let progress = audioManager.currentTime / audioManager.duration
        return totalWidth * CGFloat(progress)
    }
    
    private func seekToPosition(_ xPosition: CGFloat, totalWidth: CGFloat) {
        let progress = max(0, min(1, xPosition / totalWidth))
        let newTime = audioManager.duration * Double(progress)
        audioManager.seek(to: newTime)
    }
    
    private func formatTime(_ time: TimeInterval) -> String {
        // Check if time is NaN or infinite
        if time.isNaN || time.isInfinite {
            return "00:00"
        }
        let minutes = Int(time) / 60
        let seconds = Int(time) % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
}

// Preview provider
struct TranscriptTabView_Previews: PreviewProvider {
    static var previews: some View {
        let audioManager = AudioManager()
        return TranscriptTabView(audioManager: audioManager, noteId: UUID())
            .padding()
            .background(Color.gray.opacity(0.1))
    }
}

struct TranscriptEntryInsert: Encodable {
    let note_id: UUID
    let timestamp_text: String
    let timestamp_seconds: Double
    let text_content: String
    let entry_order: Int
}
