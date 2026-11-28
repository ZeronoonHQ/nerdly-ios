import SwiftUI
import Foundation
import AVFoundation
import Speech
import Supabase

// MARK: - Data Models
struct FeynmanTest: Codable, Identifiable {
    let id: UUID
    let note_id: UUID
    let user_id: UUID
    let created_at: String
    let updated_at: String
}

struct FeynmanQuestion: Codable, Identifiable {
    let id: UUID
    let test_id: UUID
    let question_text: String
    var answer_text: String?
    var is_correct: Bool?
    let order_index: Int
    let created_at: String
}

// MARK: - Test Manager
@MainActor
class FeynmanTestManager: ObservableObject {
    @Published var currentTest: FeynmanTest?
    @Published var questions: [FeynmanQuestion] = []
    @Published var currentQuestionIndex = 0
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var testCompleted = false
    
    private let supabase = SupabaseManager.shared.client
    private let openAIService = OpenAIService()
    
    var currentQuestion: FeynmanQuestion? {
        guard currentQuestionIndex < questions.count else { return nil }
        return questions[currentQuestionIndex]
    }
    
    var totalQuestions: Int {
        questions.count
    }
    
    var progress: Double {
        guard totalQuestions > 0 else { return 0 }
        return Double(currentQuestionIndex + 1) / Double(totalQuestions)
    }
    
    func loadOrCreateTest(for noteId: UUID, userId: UUID) async {
        isLoading = true
        errorMessage = nil
        
        do {
            // Check if test already exists
            let existingTests: [FeynmanTest] = try await supabase
                .from("feynman_tests")
                .select()
                .eq("note_id", value: noteId)
                .execute()
                .value
            
            if let existingTest = existingTests.first {
                // Load existing test and questions
                currentTest = existingTest
                await loadQuestions(for: existingTest.id)
            } else {
                // Create new test
                await createNewTest(for: noteId, userId: userId)
            }
        } catch {
            errorMessage = "Failed to load test: \(error.localizedDescription)"
        }
        
        isLoading = false
    }
    
    private func loadQuestions(for testId: UUID) async {
        do {
            let loadedQuestions: [FeynmanQuestion] = try await supabase
                .from("feynman_questions")
                .select()
                .eq("test_id", value: testId)
                .order("order_index")
                .execute()
                .value
            
            questions = loadedQuestions
        } catch {
            errorMessage = "Failed to load questions: \(error.localizedDescription)"
        }
    }
    
    private func createNewTest(for noteId: UUID, userId: UUID) async {
        do {
            // First, get the note content
            
            print("notes")
            print(noteId)
            
            let notes: [DatabaseNote] = try await supabase
                .from("notes")
                .select()
                .eq("id", value: noteId)
                .execute()
                .value
            
            print(notes)
            
            guard let note = notes.first else {
                errorMessage = "Note not found"
                return
            }
            
            // Generate questions using OpenAI
            let generatedQuestions = await openAIService.generateFeynmanQuestions(from: note.original_text_content)
            
            // Create the test record
            let newTest = FeynmanTest(
                id: UUID(),
                note_id: noteId,
                user_id: userId,
                created_at: ISO8601DateFormatter().string(from: Date()),
                updated_at: ISO8601DateFormatter().string(from: Date())
            )
            
            try await supabase
                .from("feynman_tests")
                .insert(newTest)
                .execute()
            
            currentTest = newTest
            
            // Insert questions
            let questionsToInsert = generatedQuestions.enumerated().map { index, questionText in
                FeynmanQuestion(
                    id: UUID(),
                    test_id: newTest.id,
                    question_text: questionText,
                    answer_text: nil,
                    is_correct: nil,
                    order_index: index,
                    created_at: ISO8601DateFormatter().string(from: Date())
                )
            }
            
            try await supabase
                .from("feynman_questions")
                .insert(questionsToInsert)
                .execute()
            
            questions = questionsToInsert
            
        } catch {
            errorMessage = "Failed to create test: \(error.localizedDescription)"
        }
    }
    
    func submitAnswer(_ answer: String) async {
        guard currentQuestionIndex < questions.count else { return }
        
        // Update the current question with the answer
        questions[currentQuestionIndex].answer_text = answer
        
        do {
            // Evaluate the answer using OpenAI
            let isCorrect = await openAIService.evaluateAnswer(
                question: questions[currentQuestionIndex].question_text,
                answer: answer
            )
            
            questions[currentQuestionIndex].is_correct = isCorrect
            
            let updateData = UpdateData(answer_text: answer, is_correct: isCorrect)

            try await supabase
                .from("feynman_questions")
                .update(updateData)
                .eq("id", value: questions[currentQuestionIndex].id)
                .execute()

            
        } catch {
            errorMessage = "Failed to submit answer: \(error.localizedDescription)"
        }
    }
    
    func nextQuestion() {
        if currentQuestionIndex < totalQuestions - 1 {
            currentQuestionIndex += 1
        } else {
            testCompleted = true
        }
    }
    
    func previousQuestion() {
        if currentQuestionIndex > 0 {
            currentQuestionIndex -= 1
        }
    }
    
    func skipQuestion() {
        nextQuestion()
    }
    
    var testResults: (score: Int, total: Int, correctAnswers: [FeynmanQuestion]) {
        let answeredQuestions = questions.filter { $0.answer_text != nil }
        let correctAnswers = answeredQuestions.filter { $0.is_correct == true }
        return (correctAnswers.count, answeredQuestions.count, correctAnswers)
    }
}

// MARK: - OpenAI Service
class OpenAIService {
    
    func generateFeynmanQuestions(from content: String) async -> [String] {
        let prompt = """
        Generate 3-5 simple Feynman-style questions based on this content:
        
        "\(content)"
        
        Each question should prompt the user to explain the concept like they are explaining it to a 5-year-old. 
        Return only the questions as a JSON array of strings.
        """
        
        let requestBody: [String: Any] = [
            "model": "gpt-4.1-mini-2025-04-14",
            "messages": [
                [
                    "role": "system",
                    "content": "You are an educational assistant that creates Feynman-style questions. Return only a JSON array of question strings."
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
            if let content = response["choices"] as? [[String: Any]],
               let firstChoice = content.first,
               let message = firstChoice["message"] as? [String: Any],
               let text = message["content"] as? String,
               let data = text.data(using: .utf8),
               let questions = try? JSONSerialization.jsonObject(with: data) as? [String] {
                return questions
            }
        } catch {
            print("Error generating questions: \(error)")
        }
        
        // Fallback questions if API fails
        return [
            "Can you explain the main idea from your notes like you're talking to a 5-year-old?",
            "What's the most important thing someone should know about this topic?",
            "How would you teach this concept to a friend who's never heard of it before?"
        ]
    }
    
    func evaluateAnswer(question: String, answer: String) async -> Bool {
        let prompt = """
        Question: \(question)
        Answer: \(answer)
        
        Evaluate if this answer demonstrates a good understanding of the concept using the Feynman technique criteria:
        - Uses simple language
        - Explains the concept clearly
        - Shows understanding rather than memorization
        
        Respond with only "true" if the answer is good, or "false" if it needs improvement.
        """
        
        let requestBody: [String: Any] = [
            "model": "gpt-4.1-mini-2025-04-14",
            "messages": [
                [
                    "role": "system",
                    "content": "You are an educational evaluator. Respond with only 'true' or 'false'."
                ],
                [
                    "role": "user",
                    "content": prompt
                ]
            ],
            "max_tokens": 10,
            "temperature": 0.1
        ]
        
        do {
            let response = await makeOpenAIRequest(body: requestBody)
            if let content = response["choices"] as? [[String: Any]],
               let firstChoice = content.first,
               let message = firstChoice["message"] as? [String: Any],
               let text = message["content"] as? String {
                return text.lowercased().contains("true")
            }
        } catch {
            print("Error evaluating answer: \(error)")
        }
        
        // Default to true if evaluation fails
        return true
    }
    
    /// Claude via apps-api (OpenAI-shaped request and reply; no API key in the app).
    private func makeOpenAIRequest(body: [String: Any], json: Bool = false) async -> [String: Any] {
        await AppsAPI.chat(body, json: json)
    }
}

// MARK: - Enhanced Main View
struct NerdlyQuestionView: View {
    let noteId: UUID
    let userId: UUID
    
    @StateObject private var testManager = FeynmanTestManager()
    @StateObject private var speechRecognizer = SpeechRecognizer()
    @StateObject private var callManager = CallManager()
    
    @State private var isRecording = false
    @State private var isThinking = false
    @State private var pulseScale: CGFloat = 1.0
    @State private var rotationAngle: Double = 0
    @State private var showHint = false
    @State private var currentAnswer = ""
    @State private var showResults = false
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Dynamic background
                LinearGradient(
                    gradient: Gradient(stops: [
                        .init(color: AppColors.thirdColor, location: 0.0),
                        .init(color: Color.white, location: 0.4),
                        .init(color: AppColors.tagBackground(AppColors.secondaryColor), location: 1.0)
                    ]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
                
                if testManager.isLoading {
                    LoadingView()
                } else if testManager.testCompleted {
                    ResultsView(testManager: testManager)
                } else {
                    MainTestView()
                }
            }
        }
        .task {
            await testManager.loadOrCreateTest(for: noteId, userId: userId)
        }
        .onChange(of: speechRecognizer.transcribedText) { newText in
            currentAnswer = newText
        }
        .alert("Error", isPresented: .init(
            get: { testManager.errorMessage != nil },
            set: { _ in testManager.errorMessage = nil }
        )) {
            Button("OK") { }
        } message: {
            Text(testManager.errorMessage ?? "")
        }
        .fullScreenCover(isPresented: $showResults) {
            ResultsView(testManager: testManager)
        }
    }
    
    @ViewBuilder
    private func MainTestView() -> some View {
        ScrollView{
            VStack(spacing: 0) {
                // Header with progress
                HeaderView()
                
                Spacer()
                
                // Main content
                VStack(spacing: 40) {
                    // AI Brain visualization
                    BrainVisualization().navigationBarBackButtonHidden(true)
                    
                    // Question card
                    if let question = testManager.currentQuestion {
                        QuestionCard(question: question)
                    }
                }
                
                Spacer()
                
                // Voice controls
                VoiceControlsView()
            }.navigationBarBackButtonHidden(true)
        }.navigationBarBackButtonHidden(true)
    }
    
    @ViewBuilder
    private func HeaderView() -> some View {
        VStack(spacing: 15) {
            HStack {
                Button(action: {
                    // Handle back navigation
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .medium))
                        Text("Back")
                            .font(.system(size: 16, weight: .medium))
                    }
                    .foregroundColor(AppColors.primaryColor)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(
                        Capsule()
                            .fill(AppColors.cardBackground)
                            .shadow(color: AppColors.primaryColor.opacity(0.1), radius: 8, x: 0, y: 2)
                    )
                }
                
                Spacer()
                
                Text("Feynman Test")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(AppColors.primaryColor)
            }
            
            // Progress indicator
            VStack(spacing: 8) {
                HStack {
                    Text("Question \(testManager.currentQuestionIndex + 1)")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(AppColors.textColor)
                    Spacer()
                    Text("of \(testManager.totalQuestions)")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.gray)
                }
                
                ProgressView(value: testManager.progress)
                    .progressViewStyle(LinearProgressViewStyle(tint: AppColors.primaryColor))
                    .scaleEffect(x: 1, y: 2, anchor: .center)
                    .background(AppColors.lightGray)
                    .clipShape(Capsule())
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 10)
    }
    
    @ViewBuilder
    private func BrainVisualization() -> some View {
        ZStack {
            // Outer glow rings (smaller)
            ForEach(0..<3) { i in
                Circle()
                    .stroke(
                        LinearGradient(
                            gradient: Gradient(colors: [
                                AppColors.secondaryColor.opacity(0.6),
                                AppColors.primaryColor.opacity(0.3)
                            ]),
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.5
                    )
                    .frame(width: 80 + CGFloat(i * 15), height: 80 + CGFloat(i * 15))
                    .opacity(isThinking ? 0.8 : 0.3)
                    .scaleEffect(pulseScale + CGFloat(i) * 0.05)
                    .animation(
                        .easeInOut(duration: 2.0 + Double(i) * 0.4)
                        .repeatForever(autoreverses: true),
                        value: pulseScale
                    )
            }

            // Central brain symbol
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            gradient: Gradient(colors: [
                                AppColors.cardBackground,
                                AppColors.thirdColor
                            ]),
                            center: .center,
                            startRadius: 0,
                            endRadius: 40
                        )
                    )
                    .frame(width: 60, height: 60)
                    .shadow(color: AppColors.primaryColor.opacity(0.2), radius: 8, x: 0, y: 3)

                // Knowledge network pattern
                ZStack {
                    ForEach(0..<6) { i in
                        Circle()
                            .fill(AppColors.primaryColor.opacity(0.7))
                            .frame(width: 4, height: 4)
                            .offset(
                                x: cos(Double(i) * .pi / 3 + rotationAngle) * 15,
                                y: sin(Double(i) * .pi / 3 + rotationAngle) * 15
                            )
                    }

                    Circle()
                        .fill(AppColors.secondaryColor)
                        .frame(width: 10, height: 10)
                        .shadow(color: AppColors.secondaryColor, radius: 3, x: 0, y: 0)
                }
                .rotationEffect(.degrees(rotationAngle))
                .animation(
                    .linear(duration: 8.0)
                    .repeatForever(autoreverses: false),
                    value: rotationAngle
                )

                Image(systemName: "brain.head.profile")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(AppColors.primaryColor)
            }
        }
        .frame(width: 120, height: 120) // Limit bounding box
        .onAppear {
            withAnimation {
                pulseScale = 1.1
                rotationAngle = 360
                isThinking = true
            }
        }
    }

    
    @ViewBuilder
    private func QuestionCard(question: FeynmanQuestion) -> some View {
        VStack(spacing: 20) {
            HStack {
                Image(systemName: "quote.bubble.fill")
                    .font(.title3)
                    .foregroundColor(AppColors.secondaryColor)
                
                Text("Feynman Challenge")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(AppColors.primaryColor)
                
                Spacer()
                
                Button(action: {
                    showHint.toggle()
                }) {
                    Image(systemName: "questionmark.circle.fill")
                        .font(.title3)
                        .foregroundColor(AppColors.secondaryColor)
                }
            }
            
            Text(question.question_text)
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(AppColors.textColor)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
            
            Button(action: {
                speakQuestion(question.question_text)
            }) {
                HStack {
                    Image(systemName: "speaker.wave.2.fill")
                    Text("Listen to Question")
                }
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(AppColors.primaryColor)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(
                    Capsule()
                        .fill(AppColors.tagBackground(AppColors.primaryColor))
                )
            }
        }
        .padding(24)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(AppColors.cardBackground)
                .shadow(color: AppColors.primaryColor.opacity(0.1), radius: 12, x: 0, y: 4)
        )
        .padding(.horizontal, 20)
        .onAppear {
            // Automatically speak the question when it appears
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                speakQuestion(question.question_text)
            }
        }
    }
    
    @ViewBuilder
    private func VoiceControlsView() -> some View {
        VStack(spacing: 30) {
            if showHint {
                Text("💡 Remember: Explain it simply, like you're teaching a curious child!")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(AppColors.primaryColor)
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(AppColors.tagBackground(AppColors.secondaryColor))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(AppColors.secondaryColor.opacity(0.3), lineWidth: 1)
                            )
                    )
                    .padding(.horizontal, 20)
                    .transition(.opacity.combined(with: .scale))
            }
            
            VStack(spacing: 12) {
                Text(isRecording ? "I'm listening..." : "Tap to start explaining")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(isRecording ? AppColors.primaryColor : .gray)
                
                Text(isRecording ? "Speak clearly and take your time" : "Use simple words and examples")
                    .font(.system(size: 14))
                    .foregroundColor(.gray)
                
                if !currentAnswer.isEmpty {
                    Text("Your answer: \(currentAnswer)")
                        .font(.system(size: 12))
                        .foregroundColor(.gray)
                        .padding(.top, 4)
                        .lineLimit(3)
                }
            }
            
            // Control buttons
            HStack(spacing: 40) {
                // Skip button
                Button(action: {
                    testManager.skipQuestion()
                }) {
                    VStack(spacing: 8) {
                        Image(systemName: "forward.fill")
                            .font(.title2)
                            .foregroundColor(AppColors.primaryColor)
                            .frame(width: 50, height: 50)
                            .background(
                                Circle()
                                    .fill(AppColors.tagBackground(AppColors.primaryColor))
                                    .overlay(
                                        Circle()
                                            .stroke(AppColors.primaryColor.opacity(0.3), lineWidth: 1)
                                    )
                            )
                        
                        Text("Skip")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(AppColors.primaryColor)
                    }
                }
                
                // Main record button
                Button(action: {
                    handleRecordingToggle()
                }) {
                    ZStack {
                        Circle()
                            .fill(
                                LinearGradient(
                                    gradient: Gradient(colors: [
                                        AppColors.primaryColor,
                                        AppColors.primaryColor.opacity(0.8)
                                    ]),
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: isRecording ? 90 : 80, height: isRecording ? 90 : 80)
                            .shadow(color: AppColors.primaryColor.opacity(0.4), radius: isRecording ? 20 : 10, x: 0, y: 5)
                        
                        if isRecording {
                            Circle()
                                .stroke(AppColors.cardBackground, lineWidth: 3)
                                .frame(width: 95, height: 95)
                                .opacity(0.8)
                        }
                        
                        Image(systemName: isRecording ? "stop.fill" : "mic.fill")
                            .font(.system(size: isRecording ? 24 : 22, weight: .medium))
                            .foregroundColor(.white)
                    }
                }
                .scaleEffect(isRecording ? 1.1 : 1.0)
                
                // Submit button (only show when there's an answer)
                Button(action: {
                    submitCurrentAnswer()
                }) {
                    VStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title2)
                            .foregroundColor(currentAnswer.isEmpty ? .gray : AppColors.secondaryColor)
                            .frame(width: 50, height: 50)
                            .background(
                                Circle()
                                    .fill(AppColors.tagBackground(currentAnswer.isEmpty ? .gray : AppColors.secondaryColor))
                                    .overlay(
                                        Circle()
                                            .stroke((currentAnswer.isEmpty ? .gray : AppColors.secondaryColor).opacity(0.3), lineWidth: 1)
                                    )
                            )
                        
                        Text("Submit")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(currentAnswer.isEmpty ? .gray : AppColors.secondaryColor)
                    }
                }
                .disabled(currentAnswer.isEmpty)
            }
        }
        .padding(.bottom, 40)
    }
    
    @ViewBuilder
    private func LoadingView() -> some View {
        VStack(spacing: 20) {
            ProgressView()
                .scaleEffect(1.5)
                .tint(AppColors.primaryColor)
            
            Text("Preparing your Feynman Test...")
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(AppColors.textColor)
            
            Text("This may take a moment while we generate personalized questions")
                .font(.system(size: 14))
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
        }
        .padding(40)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(AppColors.cardBackground)
                .shadow(color: AppColors.primaryColor.opacity(0.1), radius: 12, x: 0, y: 4)
        )
        .padding(.horizontal, 20)
    }
    
    // MARK: - Helper Functions
    private func handleRecordingToggle() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
            isRecording.toggle()
        }
        
        if isRecording {
            currentAnswer = ""
            speechRecognizer.startTranscribing()
        } else {
            speechRecognizer.stopTranscribing()
        }
    }
    
    private func submitCurrentAnswer() {
        guard !currentAnswer.isEmpty else { return }
        
        Task {
            await testManager.submitAnswer(currentAnswer)
            currentAnswer = ""
            testManager.nextQuestion()
        }
    }
    
    private func speakQuestion(_ text: String) {
        // ElevenLabs text-to-speech through apps-api (the key stays on the server)
        Task {
            do {
                let audio = try await AppsAPI.postJSON("nerdly/tts", ["text": text], timeout: 60)
                await MainActor.run {
                    MyAudioManager.shared.play(data: audio)
                }
            } catch {
                print("Speech failed: \(error.localizedDescription)")
            }
        }
    }
}

// MARK: - Results View
struct ResultsView: View {
    @ObservedObject var testManager: FeynmanTestManager
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        VStack(spacing: 30) {
            // Header
            VStack(spacing: 10) {
                Text("Test Complete! 🎉")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(AppColors.primaryColor)
                
                Text("Here's how you did with the Feynman Technique")
                    .font(.system(size: 16))
                    .foregroundColor(.gray)
                    .multilineTextAlignment(.center)
            }
            
            // Score display
            let results = testManager.testResults
            VStack(spacing: 20) {
                ZStack {
                    Circle()
                        .stroke(AppColors.lightGray, lineWidth: 8)
                        .frame(width: 120, height: 120)
                    
                    Circle()
                        .trim(from: 0, to: Double(results.score) / Double(results.total))
                        .stroke(AppColors.primaryColor, lineWidth: 8)
                        .frame(width: 120, height: 120)
                        .rotationEffect(.degrees(-90))
                        .animation(.easeInOut(duration: 1.0), value: results.score)
                    
                    VStack {
                        Text("\(results.score)")
                            .font(.system(size: 36, weight: .bold))
                            .foregroundColor(AppColors.primaryColor)
                        Text("out of \(results.total)")
                            .font(.system(size: 14))
                            .foregroundColor(.gray)
                    }
                }
                
                Text(getScoreMessage(score: results.score, total: results.total))
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(AppColors.textColor)
                    .multilineTextAlignment(.center)
            }
            .padding(30)
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(AppColors.cardBackground)
                    .shadow(color: AppColors.primaryColor.opacity(0.1), radius: 12, x: 0, y: 4)
            )
            
            // Detailed results
            ScrollView {
                LazyVStack(spacing: 15) {
                    ForEach(Array(testManager.questions.enumerated()), id: \.element.id) { index, question in
                        QuestionResultCard(question: question, index: index + 1)
                    }
                }
                .padding(.horizontal, 20)
            }
            
            Spacer()
            
            // Action buttons
            VStack(spacing: 15) {
                Button(action: {
                    // Retake test
                    testManager.currentQuestionIndex = 0
                    testManager.testCompleted = false
                    
                    // Clear previous answers
                    for i in 0..<testManager.questions.count {
                        testManager.questions[i].answer_text = nil
                        testManager.questions[i].is_correct = nil
                    }
                }) {
                    Text("Retake Test")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(
                            LinearGradient(
                                gradient: Gradient(colors: [
                                    AppColors.primaryColor,
                                    AppColors.primaryColor.opacity(0.8)
                                ]),
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .clipShape(Capsule())
                }
                
                Button(action: {
                    dismiss()
                }) {
                    Text("Back to Notes")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(AppColors.primaryColor)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(
                            Capsule()
                                .stroke(AppColors.primaryColor, lineWidth: 2)
                        )
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
        }
        .background(
            LinearGradient(
                gradient: Gradient(stops: [
                    .init(color: AppColors.thirdColor, location: 0.0),
                    .init(color: Color.white, location: 0.4),
                    .init(color: AppColors.tagBackground(AppColors.secondaryColor), location: 1.0)
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
        )
    }
    
    private func getScoreMessage(score: Int, total: Int) -> String {
        let percentage = total > 0 ? Double(score) / Double(total) : 0
        
        switch percentage {
        case 0.8...:
            return "Excellent! You've mastered the Feynman Technique! 🌟"
        case 0.6..<0.8:
            return "Good work! You're getting the hang of simple explanations! 👏"
        case 0.4..<0.6:
            return "Nice effort! Keep practicing breaking down complex ideas! 💪"
        default:
            return "Great start! Remember to use simple words and examples! 📚"
        }
    }
}

// MARK: - Question Result Card
struct QuestionResultCard: View {
    let question: FeynmanQuestion
    let index: Int
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 8) {
                    Text("\(index)")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 24, height: 24)
                        .background(
                            Circle()
                                .fill(AppColors.primaryColor)
                        )
                    
                    Text("Question \(index)")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(AppColors.textColor)
                }
                
                Spacer()
                
                ResultBadge(isCorrect: question.is_correct, hasAnswer: question.answer_text != nil)
            }
            
            Text(question.question_text)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(AppColors.textColor)
                .lineSpacing(2)
            
            if let answer = question.answer_text {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Your Answer:")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.gray)
                    
                    Text(answer)
                        .font(.system(size: 14))
                        .foregroundColor(AppColors.textColor)
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(AppColors.lightGray.opacity(0.3))
                        )
                }
            } else {
                Text("Skipped")
                    .font(.system(size: 14))
                    .foregroundColor(.gray)
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(AppColors.lightGray.opacity(0.3))
                    )
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(AppColors.cardBackground)
                .shadow(color: AppColors.primaryColor.opacity(0.05), radius: 8, x: 0, y: 2)
        )
    }
}

// MARK: - Result Badge
struct ResultBadge: View {
    let isCorrect: Bool?
    let hasAnswer: Bool
    
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: iconName)
                .font(.system(size: 12, weight: .medium))
            
            Text(badgeText)
                .font(.system(size: 12, weight: .medium))
        }
        .foregroundColor(badgeColor)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(badgeColor.opacity(0.1))
                .overlay(
                    Capsule()
                        .stroke(badgeColor.opacity(0.3), lineWidth: 1)
                )
        )
    }
    
    private var iconName: String {
        if !hasAnswer {
            return "minus.circle.fill"
        } else if isCorrect == true {
            return "checkmark.circle.fill"
        } else {
            return "xmark.circle.fill"
        }
    }
    
    private var badgeText: String {
        if !hasAnswer {
            return "Skipped"
        } else if isCorrect == true {
            return "Great!"
        } else {
            return "Try Again"
        }
    }
    
    private var badgeColor: Color {
        if !hasAnswer {
            return .gray
        } else if isCorrect == true {
            return .green
        } else {
            return .orange
        }
    }
}


// MARK: - Your existing classes (keep these as they are)
class MyAudioManager {
    static let shared = MyAudioManager()
    var player: AVAudioPlayer?
    
    func play(data: Data) {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
            try AVAudioSession.sharedInstance().setActive(true)
            
            self.player = try AVAudioPlayer(data: data)
            self.player?.prepareToPlay()
            self.player?.play()
            print("Playing ElevenLabs audio.")
        } catch {
            print("Error playing audio: \(error)")
        }
    }
}

class SpeechRecognizer: NSObject, ObservableObject {
    private let audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var recognitionTask: SFSpeechRecognitionTask?
    @Published var transcribedText: String = ""
    
    override init() {
        super.init()
        setupAudioSession()
    }
    
    private func setupAudioSession() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            print("Failed to set up audio session: \(error)")
        }
    }
    
    func startTranscribing() {
        SFSpeechRecognizer.requestAuthorization { status in
            DispatchQueue.main.async {
                guard status == .authorized else {
                    print("Speech recognition not authorized")
                    return
                }
                self.startSession()
            }
        }
    }
    
    private func startSession() {
        stopTranscribing()
        
        do {
            try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
            try AVAudioSession.sharedInstance().setActive(true)
            
            let node = audioEngine.inputNode
            node.removeTap(onBus: 0)
            
            let recordingFormat = node.outputFormat(forBus: 0)
            
            guard recordingFormat.sampleRate > 0 && recordingFormat.channelCount > 0 else {
                print("Invalid recording format: sampleRate=\(recordingFormat.sampleRate), channels=\(recordingFormat.channelCount)")
                return
            }
            
            request = SFSpeechAudioBufferRecognitionRequest()
            guard let request = request else {
                print("Failed to create speech recognition request")
                return
            }
            
            request.shouldReportPartialResults = true
            
            node.installTap(onBus: 0, bufferSize: 4096, format: recordingFormat) { buffer, _ in
                request.append(buffer)
            }
            
            audioEngine.prepare()
            try audioEngine.start()
            
            recognitionTask = recognizer?.recognitionTask(with: request) { [weak self] result, error in
                guard let self = self else { return }
                
                if let result = result {
                    DispatchQueue.main.async {
                        self.transcribedText = result.bestTranscription.formattedString
                    }
                }
                
                if let error = error {
                    print("Recognition error: \(error)")
                    DispatchQueue.main.async {
                        self.stopTranscribing()
                    }
                } else if result?.isFinal == true {
                    DispatchQueue.main.async {
                        self.stopTranscribing()
                    }
                }
            }
            
        } catch {
            print("Failed to start transcription: \(error)")
            stopTranscribing()
        }
    }
    
    func stopTranscribing() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        
        audioEngine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        request = nil
        recognitionTask?.cancel()
        recognitionTask = nil
    }
    
    deinit {
        stopTranscribing()
    }
}

// MARK: - Preview
struct NerdlyQuestionView_Previews: PreviewProvider {
    static var previews: some View {
        NerdlyQuestionView(
            noteId: UUID(),
            userId: UUID()
        )
    }
}

struct UpdateData: Encodable, Sendable {
    let answer_text: String
    let is_correct: Bool
}
