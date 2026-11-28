//
//  NoteNerdlyAiSheet.swift
//  Nerdly
//
//  Created by Fort on 18/05/2025.
//

import Foundation
import SwiftUI

// MARK: - Chat Message Model
struct ChatMessage: Identifiable {
    let id = UUID()
    let content: String
    let isUser: Bool
    let timestamp: Date
}

// MARK: - Main View
struct NoteNerdlyAISheet: View {
    @Binding var isSheetPresented: Bool
    let note: Note
    @State private var inputText = ""
    @State private var isThinking = false
    @State private var chatMessages: [ChatMessage] = []
    @State private var aiService = SheetOpenAIService()
    
    var body: some View {
        ZStack {
            AppColors.thirdColor.ignoresSafeArea()
            VStack(spacing: 0) {
                // Header
                HStack {
                    Image(systemName: "sparkles")
                        .font(.system(size: 20))
                        .foregroundColor(AppColors.primaryColor)
                    Text("Nerdly AI on: \(note.title)")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(AppColors.textColor)
                        .lineLimit(1)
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
                
                // Chat Messages Area
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 16) {
                            // Welcome message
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
                }
                
                // Input area
                inputArea
            }
        }
        .onAppear {
            // Optional: Add initial context or greeting
        }
    }
    
    // MARK: - Welcome Message
    private var welcomeMessage: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Hello! I'm Nerdly. How can I help you with '\(note.title)'?")
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(AppColors.textColor)
            
            Text("Ask me to explain concepts from this note, summarize it, or generate questions based on its content.")
                .font(.system(size: 16))
                .foregroundColor(.secondary)
            
            VStack(alignment: .leading, spacing: 10) {
                Text("For example, related to '\(note.title)', you could ask:")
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
    }
    
    // MARK: - Input Area
    private var inputArea: some View {
        VStack(spacing: 12) {
            HStack(alignment: .bottom, spacing: 10) {
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $inputText)
                        .frame(minHeight: 40, maxHeight: 100)
                        .padding(10)
                        .background(Color.clear)
                    
                    if inputText.isEmpty {
                        Text("Ask about '\(note.title)'...")
                            .foregroundColor(.gray)
                            .padding(.leading, 14)
                            .padding(.top, 18)
                            .allowsHitTesting(false)
                    }
                }
                .background(AppColors.lightGray)
                .cornerRadius(20)
                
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
            "Summarize this note",
            "What are the key points of '\(note.title)'?",
            "Create study questions based on this content",
            "Explain the main concepts in simple terms"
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
            do {
                let response = await aiService.getChatResponse(
                    userMessage: currentInput,
                    noteContent: note.content ?? "",
                    noteTitle: note.title
                )
                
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
    }
}

// MARK: - Chat Bubble Component
struct ChatBubble: View {
    let message: ChatMessage
    
    var body: some View {
        HStack {
            if message.isUser {
                Spacer()
                VStack(alignment: .trailing) {
                    Text(message.content)
                        .padding(12)
                        .background(AppColors.primaryColor)
                        .foregroundColor(.white)
                        .cornerRadius(16, corners: [.topLeft, .bottomLeft, .bottomRight])
                    
                    Text(formatTime(message.timestamp))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .padding(.trailing, 4)
                }
                .frame(maxWidth: UIScreen.main.bounds.width * 0.75, alignment: .trailing)
            } else {
                VStack(alignment: .leading) {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 16))
                            .foregroundColor(AppColors.primaryColor)
                            .padding(.top, 2)
                        
                        Text(message.content)
                            .padding(12)
                            .background(Color.white)
                            .foregroundColor(AppColors.textColor)
                            .cornerRadius(16, corners: [.topRight, .bottomLeft, .bottomRight])
                            .shadow(color: Color.black.opacity(0.05), radius: 2, x: 0, y: 1)
                    }
                    
                    Text(formatTime(message.timestamp))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .padding(.leading, 28)
                }
                .frame(maxWidth: UIScreen.main.bounds.width * 0.75, alignment: .leading)
                Spacer()
            }
        }
    }
    
    private func formatTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}

// MARK: - OpenAI Service
class SheetOpenAIService: ObservableObject {
    
    func getChatResponse(userMessage: String, noteContent: String, noteTitle: String) async -> String {
        let systemPrompt = """
        You are Nerdly, an AI assistant specialized in helping students understand and learn from their notes. 
        You have access to a note titled "\(noteTitle)" with the following content:
        
        \(noteContent)
        
        Your role is to:
        1. Answer questions about the note content
        2. Explain concepts in simple, clear terms
        3. Create study questions or summaries when asked
        4. Help students understand difficult topics
        5. Use the Feynman Technique - explain complex ideas simply
        
        Always be helpful, encouraging, and educational in your responses.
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
        
        // Fallback response
        return "I'm sorry, I'm having trouble processing your request right now. Please try again later."
    }
    
    func generateFeynmanQuestions(from content: String) async -> [String] {
        let prompt = """
        Based on the following note content, generate 5 thoughtful questions that would help a student understand and remember the key concepts using the Feynman Technique. The questions should encourage simple explanations and deep understanding.
        
        Note content:
        \(content)
        
        Return the questions as a JSON array of strings.
        """
        
        let requestBody: [String: Any] = [
            "model": "gpt-4.1-mini-2025-04-14",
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
            print("Error generating questions: \(error)")
        }
        
        // Fallback questions
        return [
            "What is the main concept explained in this note?",
            "How would you explain this topic to a 5-year-old?",
            "What are the key takeaways from this content?",
            "How does this concept relate to what you already know?",
            "What questions do you still have about this topic?"
        ]
    }
    
    /// Claude via apps-api (OpenAI-shaped request and reply; no API key in the app).
    private func makeOpenAIRequest(body: [String: Any], json: Bool = false) async -> [String: Any] {
        await AppsAPI.chat(body, json: json)
    }
}

