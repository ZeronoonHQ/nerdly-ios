//
//  Quiz.swift
//  Nerdly
//
//  Created by Fort on 18/05/2025.
//

import Foundation
import SwiftUI
import Combine
import Supabase

struct Quiz: Identifiable, Codable {
    let id: UUID
    var userId: UUID
    var noteId: UUID?
    let topic: String
    let difficultyLevel: Int
    var timeLimit: TimeInterval?
    let createdAt: Date?
    let updatedAt: Date?
    
    // Store raw JSON strings if coming from DB
    private var questionsRaw: [String]?

    // Exposed decoded version
    var questions: [QuizQuestion] {
            get {
                (questionsRaw ?? []).compactMap { json in
                    try? JSONDecoder().decode(QuizQuestion.self, from: Data(json.utf8))
                }
            }
            set {
                questionsRaw = newValue.compactMap { question in
                    guard let data = try? JSONEncoder().encode(question) else { return nil }
                    return String(data: data, encoding: .utf8)
                }
            }
        }
        
        // Add mutating method to update individual questions
        mutating func updateQuestion(at index: Int, with question: QuizQuestion) {
            var currentQuestions = self.questions
            guard index < currentQuestions.count else { return }
            currentQuestions[index] = question
            self.questions = currentQuestions
        }
    

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case noteId = "note_id"
        case topic
        case difficultyLevel = "difficulty_level"
        case timeLimit = "time_limit_seconds"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case questionsRaw = "questions"
    }
}

struct QuizQuestion: Identifiable, Codable {
    let id: UUID
    let quizId: UUID
    let questionText: String
    let options: [String]
    let correctAnswerIndex: Int
    let explanation: String
    var imageUrl: String?
    var difficulty: Int // 1-3, with 3 being hardest
    var questionOrder: Int?
    let createdAt: Date?
    var selectedAnswerIndex: Int? // User's selected answer

    var isCorrect: Bool? {
        guard let selectedAnswerIndex = selectedAnswerIndex else { return nil }
        return selectedAnswerIndex == correctAnswerIndex
    }

    enum CodingKeys: String, CodingKey {
        case id
        case quizId = "quiz_id"
        case questionText = "question_text"
        case options
        case correctAnswerIndex = "correct_answer_index"
        case explanation
        case imageUrl = "image_url"
        case difficulty
        case questionOrder = "question_order"
        case createdAt = "created_at"
        case selectedAnswerIndex
        // selectedAnswerIndex is not from database
    }
}

struct QuizResults {
    var totalQuestions: Int = 0
    var correctAnswers: Int = 0
    var timeTaken: TimeInterval = 0
    var unansweredQuestions: Int = 0
    
    var score: Int {
        guard totalQuestions > 0 else { return 0 }
        return Int((Double(correctAnswers) / Double(totalQuestions)) * 100)
    }
    
    var percentageCorrect: Double {
        guard totalQuestions > 0 else { return 0.0 }
        return (Double(correctAnswers) / Double(totalQuestions)) * 100.0
    }
}

class QuizManager: ObservableObject {
    @Published var currentQuiz: Quiz?
    @Published var currentQuestionIndex: Int = 0
    @Published var quizResults = QuizResults()
    @Published var isQuizActive: Bool = false
    @Published var timeRemaining: TimeInterval?
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?
    @Published var isQuizCompleted: Bool = false
    @Published var availableQuizzes: [Quiz] = []
    @Published var showExplanation: Bool = false
    
    
    
    private var timer: Timer?
    private var startTime: Date?
    private var cancellables = Set<AnyCancellable>()
    private var supabase: SupabaseClient
    
    var currentQuestion: QuizQuestion? {
        guard let quiz = currentQuiz, currentQuestionIndex < quiz.questions.count else { return nil }
        return quiz.questions[currentQuestionIndex]
    }
    
    var progress: Double {
        guard let quiz = currentQuiz, !quiz.questions.isEmpty else { return 0.0 }
        return Double(currentQuestionIndex + 1) / Double(quiz.questions.count)
    }
    
    // MARK: - Initialization
    init(supabase: SupabaseClient) {
        self.supabase = supabase
    }
    
    // MARK: - Quiz Management
    func loadQuizById(_ quizId: UUID) {
        isLoading = true
        errorMessage = nil
        
        // First fetch the quiz
        Task {
            do {
                // Fetch quiz metadata
                let quizResponse: [Quiz] = try await supabase
                    .from("quizzes")
                    .select()
                    .eq("id", value: quizId.uuidString.lowercased())
                    .execute()
                    .value
                
                guard let quiz = quizResponse.first else {
                    await MainActor.run {
                        self.errorMessage = "Quiz not found"
                        self.isLoading = false
                    }
                    return
                }
                
                // Fetch quiz questions
                var quizWithQuestions = quiz
                let questions: [QuizQuestion] = try await supabase
                    .from("quiz_questions")
                    .select()
                    .eq("quiz_id", value: quizId.uuidString.lowercased())
                    .order("question_order", ascending: true)
                    .execute()
                    .value
                
                quizWithQuestions.questions = questions
                
                await MainActor.run {
                    self.currentQuiz = quizWithQuestions
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = "Failed to load quiz: \(error.localizedDescription)"
                    self.isLoading = false
                }
            }
        }
    }
    
    func fetchQuizzes(for userId: UUID, noteId: UUID? = nil) {
        errorMessage = nil
        availableQuizzes = []
        
        Task {
            do {
                // Build the query
                var query = supabase
                    .from("quizzes")
                    .select()
                    .eq("user_id", value: userId.uuidString.lowercased())
                
                // Add note_id filter if provided
                if let noteId = noteId {
                    query = query.eq("note_id", value: noteId.uuidString.lowercased())
                }
                
                // Execute query with ordering
                let quizzes: [Quiz] = try await query
                    .order("created_at", ascending: false)
                    .execute()
                    .value
                
                // Load question counts for each quiz
                var quizzesWithQuestions: [Quiz] = []
                
                for quiz in quizzes {
                    var quizCopy = quiz
                    let questions: [QuizQuestion] = try await supabase
                        .from("quiz_questions")
                        .select()
                        .eq("quiz_id", value: quiz.id.uuidString.lowercased())
                        .order("question_order", ascending: true)
                        .execute()
                        .value
                    
                    quizCopy.questions = questions
                    quizzesWithQuestions.append(quizCopy)
                }
                
                // Update UI on main thread
                await MainActor.run {
                    self.availableQuizzes = quizzesWithQuestions
                    self.isLoading = false
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = "Failed to load quizzes: \(error.localizedDescription)"
                    self.isLoading = false
                }
            }
        }
    }
    
    func startNewQuiz() {
        guard let quiz = currentQuiz else {
            errorMessage = "No quiz available"
            return
        }
        
        // Reset quiz state
        currentQuestionIndex = 0
        isQuizActive = true
        isQuizCompleted = false
        quizResults = QuizResults()
        quizResults.totalQuestions = quiz.questions.count
        
        // Reset answers
        for i in 0..<quiz.questions.count {
            currentQuiz?.questions[i].selectedAnswerIndex = nil
        }
        
        // Start timer if time limit exists
        if let timeLimit = quiz.timeLimit {
            timeRemaining = timeLimit
            startTimer()
        }
        
        startTime = Date()
    }
    
    func endQuiz() {
        isQuizActive = false
        stopTimer()
        
        // Calculate results
        calculateResults()
        isQuizCompleted = true
    }
    
    func selectAnswer(questionIndex: Int, answerIndex: Int) {
        guard currentQuiz != nil, questionIndex < currentQuiz!.questions.count else { return }
        
        var updatedQuestion = currentQuiz!.questions[questionIndex]
        updatedQuestion.selectedAnswerIndex = answerIndex
        currentQuiz!.updateQuestion(at: questionIndex, with: updatedQuestion)
        
        // Show explanation after a short delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            withAnimation(.easeInOut(duration: 0.3)) {
                self.showExplanation = true
            }
        }
    }
    
    
    
    // MARK: - Timer Management
    private func startTimer() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self, var timeRemaining = self.timeRemaining, timeRemaining > 0 else {
                self?.endQuiz()
                return
            }
            
            timeRemaining -= 1
            self.timeRemaining = timeRemaining
            
            // End quiz if time runs out
            if timeRemaining <= 0 {
                self.endQuiz()
            }
        }
    }
    
    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }
    
    // MARK: - Results Calculation
    private func calculateResults() {
        guard let quiz = currentQuiz else { return }
        
        var correctCount = 0
        var unansweredCount = 0
        
        for question in quiz.questions {
            if let isCorrect = question.isCorrect {
                if isCorrect {
                    correctCount += 1
                }
            } else {
                unansweredCount += 1
            }
        }
        
        quizResults.correctAnswers = correctCount
        quizResults.unansweredQuestions = unansweredCount
        
        if let startTime = startTime {
            quizResults.timeTaken = Date().timeIntervalSince(startTime)
        }
    }
    
    // MARK: - Supabase Integration
    func saveQuizResults(userId: UUID) {
        guard let quiz = currentQuiz else { return }
        
        Task {
            do {
                // 1. Create quiz attempt record
                let quizAttempt = QuizAttempt(id: UUID(), quizId: quiz.id, userId: userId, totalQuestions: quizResults.totalQuestions, correctAnswers: quizResults.correctAnswers, timeTakenSeconds: quizResults.timeTaken, unansweredQuestions: quizResults.unansweredQuestions, scorePercentage: quizResults.score, attemptedAt: Date())
                
                let response = try await supabase
                    .from("quiz_attempts")
                    .insert(quizAttempt)
                    .select()
                    .single()
                    .execute()
                
                // Extract quiz attempt ID from response
                let responseData = response.data
                guard let json = try? JSONSerialization.jsonObject(with: responseData) as? [String: Any],
                      let attemptIdString = json["id"] as? String,
                      let attemptId = UUID(uuidString: attemptIdString) else {
                    throw NSError(domain: "QuizManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to get attempt ID"])
                }
                
                // 2. Save individual answers - With properly handling NULL values
                for question in quiz.questions {
                    // Create a dictionary manually to ensure proper value handling
                    
                    let answerData = QuizAttemptAnswer(quiz_attempt_id: attemptId.uuidString.lowercased(), question_id: question.id.uuidString.lowercased(), selected_answer_index: question.selectedAnswerIndex as Any as! Int, is_correct: question.isCorrect as Any as! Bool)
                    
                    // Use dictionaries to ensure proper NULL handling
                    _ = try await supabase
                        .from("quiz_attempt_answers")
                        .insert(answerData)
                        .execute()
                }
                
                await MainActor.run {
                    print("Quiz results saved successfully")
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = "Failed to save quiz results: \(error.localizedDescription)"
                    print("Error saving quiz results: \(error)")
                }
            }
        }
    }
    
    func createNewQuizFromNote(userId: UUID, noteId: UUID, difficultyLevel: Int = 2, timeLimit: Int? = 300, questionCount: Int = 5) async -> UUID? {
        isLoading = true
        errorMessage = nil
        
        do {
            // 1. Fetch the note content
            let noteResponse: [DatabaseNote] = try await supabase
                .from("notes")
                .select()
                .eq("id", value: noteId.uuidString.lowercased())
                .execute()
                .value
            
            guard let note = noteResponse.first else {
                await MainActor.run {
                    self.errorMessage = "Note not found"
                    self.isLoading = false
                }
                return nil
            }
            
            // 2. Generate quiz questions using OpenAI
            let questions = await generateQuizQuestions(
                from: note,
                difficultyLevel: difficultyLevel,
                questionCount: questionCount
            )
            
            guard !questions.isEmpty else {
                await MainActor.run {
                    self.errorMessage = "Failed to generate quiz questions"
                    self.isLoading = false
                }
                return nil
            }
            
            // 3. Create the quiz in database
            let newQuizId = UUID()
            let quizInsert = QuizInsert(
                id: newQuizId.uuidString.lowercased(),
                user_id: userId.uuidString.lowercased(),
                topic: note.title,
                difficulty_level: difficultyLevel,
                time_limit_seconds: timeLimit.map { TimeInterval($0) },
                note_id: noteId.uuidString.lowercased()
            )
            
            _ = try await supabase
                .from("quizzes")
                .insert(quizInsert)
                .execute()
            
            // 4. Add questions to database
            for (index, question) in questions.enumerated() {
                let questionInsert = QuizQuestionInsert(
                    quiz_id: newQuizId.uuidString.lowercased(),
                    question_text: question.questionText,
                    options: question.options,
                    correct_answer_index: question.correctAnswerIndex,
                    explanation: question.explanation,
                    difficulty: question.difficulty,
                    question_order: index + 1,
                    image_url: question.imageUrl
                )
                
                _ = try await supabase
                    .from("quiz_questions")
                    .insert(questionInsert)
                    .execute()
            }
            
            await MainActor.run {
                self.isLoading = false
                print("Quiz created successfully with ID: \(newQuizId)")
            }
            
            return newQuizId
            
        } catch {
            await MainActor.run {
                self.errorMessage = "Failed to create quiz: \(error.localizedDescription)"
                self.isLoading = false
            }
            return nil
        }
    }

    // Generate quiz questions using OpenAI
    private func generateQuizQuestions(from note: DatabaseNote, difficultyLevel: Int, questionCount: Int) async -> [QuizQuestion] {
        let noteContent = note.summary ?? note.original_text_content
        let difficultyText = ["Easy", "Medium", "Hard"][min(difficultyLevel - 1, 2)]
        
        let prompt = """
        Create \(questionCount) multiple choice quiz questions based on the following note content. 
        
        Note Title: \(note.title)
        Content: \(noteContent)
        
        Requirements:
        - Difficulty: \(difficultyText)
        - Each question should have 4 options (A, B, C, D)
        - Include detailed explanations for correct answers
        - Focus on key concepts and important details
        - Make questions challenging but fair
        
        Return the response as a JSON array with this exact structure:
        [
            {
                "question_text": "What is...?",
                "options": ["Option A", "Option B", "Option C", "Option D"],
                "correct_answer_index": 0,
                "explanation": "Detailed explanation of why this is correct and why others are wrong.",
                "difficulty": \(difficultyLevel)
            }
        ]
        
        Only return valid JSON, no additional text.
        """
        
        let requestBody: [String: Any] = [
            "model": "gpt-4",
            "messages": [
                [
                    "role": "system",
                    "content": "You are an expert quiz creator. Generate high-quality multiple choice questions that test comprehension and understanding."
                ],
                [
                    "role": "user",
                    "content": prompt
                ]
            ],
            "max_tokens": 2500,
            "temperature": 0.7
        ]
        
        let response = await makeOpenAIRequest(body: requestBody, json: true)
        
        guard let choices = response["choices"] as? [[String: Any]],
              let firstChoice = choices.first,
              let message = firstChoice["message"] as? [String: Any],
              let content = message["content"] as? String else {
            print("Failed to get response from OpenAI")
            return []
        }
        
        return parseQuizQuestions(from: content, noteId: UUID()) // We'll set proper IDs later
    }

    // Parse OpenAI response into QuizQuestion objects
    private func parseQuizQuestions(from jsonString: String, noteId: UUID) -> [QuizQuestion] {
        guard let data = jsonString.data(using: .utf8) else {
            print("Failed to convert string to data")
            return []
        }
        
        do {
            if let jsonArray = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                var questions: [QuizQuestion] = []
                
                for (index, questionDict) in jsonArray.enumerated() {
                    guard let questionText = questionDict["question_text"] as? String,
                          let options = questionDict["options"] as? [String],
                          let correctAnswerIndex = questionDict["correct_answer_index"] as? Int,
                          let explanation = questionDict["explanation"] as? String,
                          let difficulty = questionDict["difficulty"] as? Int else {
                        print("Failed to parse question at index \(index)")
                        continue
                    }
                    
                    let question = QuizQuestion(
                        id: UUID(),
                        quizId: UUID(), // Will be set when inserting to database
                        questionText: questionText,
                        options: options,
                        correctAnswerIndex: correctAnswerIndex,
                        explanation: explanation,
                        imageUrl: nil,
                        difficulty: difficulty,
                        questionOrder: index + 1,
                        createdAt: Date(),
                        selectedAnswerIndex: nil
                    )
                    
                    questions.append(question)
                }
                
                return questions
            }
        } catch {
            print("JSON parsing error: \(error)")
        }
        
        return []
    }

    // OpenAI API request helper
    /// Claude via apps-api (OpenAI-shaped request and reply; no API key in the app).
    private func makeOpenAIRequest(body: [String: Any], json: Bool = false) async -> [String: Any] {
        await AppsAPI.chat(body, json: json)
    }

    
    // MARK: - Quiz Creation and Management
    func createNewQuiz(userId: UUID, noteId: UUID?, topic: String, difficultyLevel: Int, timeLimit: Int?) -> UUID {
        let newQuizId = UUID()
        
        Task {
            do {
                let quizInsert = QuizInsert(
                    id: newQuizId.uuidString.lowercased(),
                    user_id: userId.uuidString.lowercased(),
                    topic: topic,
                    difficulty_level: difficultyLevel,
                    time_limit_seconds: timeLimit.map { TimeInterval($0) },
                    note_id: noteId?.uuidString.lowercased()
                )

                _ = try await supabase
                    .from("quizzes")
                    .insert(quizInsert)
                    .execute()

                await MainActor.run {
                    print("New quiz created with ID: \(newQuizId)")
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = "Failed to create quiz: \(error.localizedDescription)"
                }
            }
        }
        
        return newQuizId
    }
    
    func nextQuestion() {
        guard let quiz = currentQuiz else { return }
        
        if currentQuestionIndex < quiz.questions.count - 1 {
            currentQuestionIndex += 1
            // Reset explanation state when moving to next question
            showExplanation = false
        } else {
            // End of quiz
            endQuiz()
        }
    }

    // Fix 3: Update the previousQuestion() method in QuizManager:
    func previousQuestion() {
        if currentQuestionIndex > 0 {
            currentQuestionIndex -= 1
            // Reset explanation state when moving to previous question
            showExplanation = false
        }
    }
    
    func addQuestionToQuiz(quizId: UUID, questionText: String, options: [String], correctAnswerIndex: Int, explanation: String, imageUrl: String? = nil, difficulty: Int, questionOrder: Int) {
        Task {
            do {
                let questionInsert = QuizQuestionInsert(
                    quiz_id: quizId.uuidString.lowercased(),
                    question_text: questionText,
                    options: options,
                    correct_answer_index: correctAnswerIndex,
                    explanation: explanation,
                    difficulty: difficulty,
                    question_order: questionOrder,
                    image_url: imageUrl
                )

                _ = try await supabase
                    .from("quiz_questions")
                    .insert(questionInsert)
                    .execute()

            } catch {
                await MainActor.run {
                    self.errorMessage = "Failed to add question: \(error.localizedDescription)"
                }
            }
        }
    }
    
    func deleteQuiz(quizId: UUID) {
        Task {
            do {
                _ = try await supabase
                    .from("quizzes")
                    .delete()
                    .eq("id", value: quizId.uuidString.lowercased())
                    .execute()
                
                // Refresh the quizzes list if we're displaying multiple quizzes
                if let userId = currentQuiz?.userId {
                    await MainActor.run {
                        // Remove from local array
                        self.availableQuizzes.removeAll(where: { $0.id == quizId })
                        
                        // If this was the current quiz, clear it
                        if self.currentQuiz?.id == quizId {
                            self.currentQuiz = nil
                        }
                    }
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = "Failed to delete quiz: \(error.localizedDescription)"
                }
            }
        }
    }
    
    // MARK: - User Quiz History
    func fetchUserQuizHistory(userId: UUID, completion: @escaping ([QuizAttempt]) -> Void) {
        Task {
            do {
                let attempts: [QuizAttempt] = try await supabase
                    .from("quiz_attempts")
                    .select()
                    .eq("user_id", value: userId.uuidString.lowercased())
                    .order("attempted_at", ascending: false)
                    .execute()
                    .value
                
                // For each quiz attempt, get the quiz topic
                var attemptsWithTopics = attempts
                
                for (index, attempt) in attempts.enumerated() {
                    let quizzes: [Quiz] = try await supabase
                        .from("quizzes")
                        .select("topic")
                        .eq("id", value: attempt.quizId.uuidString.lowercased())
                        .execute()
                        .value
                    
                    if let quiz = quizzes.first {
                        attemptsWithTopics[index].quizTopic = quiz.topic
                    }
                }
                
                await MainActor.run {
                    completion(attemptsWithTopics)
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = "Failed to load quiz history: \(error.localizedDescription)"
                    completion([])
                }
            }
        }
    }
}

struct QuizTabView: View {
    @ObservedObject var quizManager: QuizManager
    @State private var selectedQuizId: UUID?
    let noteColor: Color
    let userId: UUID
    let noteId: UUID
    
    @State private var isShowingResults = false
    
    
    
    var body: some View {
        if quizManager.isLoading {
            loadingView
        } else if let errorMessage = quizManager.errorMessage {
            errorView(message: errorMessage)
        } else if quizManager.isQuizCompleted {
            quizResultsView
        } else if let currentQuestion = quizManager.currentQuestion, quizManager.isQuizActive {
            activeQuizView(question: currentQuestion)
        } else if quizManager.currentQuiz != nil {
            quizIntroView
        } else {
            quizListView
        }
    }
    
    // MARK: - Loading View
    private var loadingView: some View {
        VStack(spacing: 20) {
            ProgressView()
                .scaleEffect(1.5)
            
            Text("Loading quiz...")
                .font(.system(size: 16))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(20)
    }
    
    
    
    // MARK: - Error View
    private func errorView(message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 40))
                .foregroundColor(.orange)
            
            Text("Something went wrong")
                .font(.system(size: 18, weight: .bold))
            
            Text(message)
                .font(.system(size: 16))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            
            Button(action: {
                quizManager.errorMessage = nil
                quizManager.fetchQuizzes(for: userId, noteId: noteId)
            }) {
                Text("Try Again")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(noteColor)
                    .cornerRadius(10)
            }
            .padding(.top, 16)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - Quiz List View
    private var quizListView: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Header
            HStack {
                Text("Quizzes")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(AppColors.textColor)
                
                Spacer()
                
                Button(action: {
                    // Refresh quiz list
                    quizManager.fetchQuizzes(for: userId, noteId: noteId)
                }) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 16))
                        .foregroundColor(AppColors.primaryColor)
                }
            }
            
            if quizManager.availableQuizzes.isEmpty {
                // Empty state
                VStack(spacing: 16) {
                    Image(systemName: "questionmark.square.dashed")
                        .font(.system(size: 50))
                        .foregroundColor(.gray.opacity(0.5))
                    
                    Text("No quizzes available")
                        .font(.system(size: 18, weight: .medium))
                    
                    Text("Create new quiz from this note")
                        .font(.system(size: 16))
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                    
                    Button(action: {
                        Task {
                            if let quizId = await quizManager.createNewQuizFromNote(
                                userId: userId,
                                noteId: noteId,
                                difficultyLevel: 2,
                                timeLimit: 300,
                                questionCount: 5
                            ) {
                                // Load the newly created quiz
                                quizManager.loadQuizById(quizId)
                            }
                        }
                    }) {
                        HStack {
                            Image(systemName: "plus")
                            Text("Generate Quiz from Note")
                        }
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            LinearGradient(
                                gradient: Gradient(colors: [AppColors.primaryColor, AppColors.primaryColor.opacity(0.85)]),
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .cornerRadius(12)
                        .shadow(color: noteColor.opacity(0.3), radius: 6, x: 0, y: 3)
                    }
                    
                }
                .padding(24)
                .frame(maxWidth: .infinity)
                .background(Color.white)
                .cornerRadius(16)
                .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
            } else {
                // List of quizzes
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(quizManager.availableQuizzes) { quiz in
                            quizCard(quiz: quiz)
                                .onTapGesture {
                                    quizManager.loadQuizById(quiz.id)
                                }
                        }
                    }
                }
            }
            
            Spacer()
            
             
            
        }
        .padding(20)
        .onAppear {
            quizManager.fetchQuizzes(for: userId, noteId: noteId)
        }
    }
    
    private func moveToQuestion(_ direction: QuestionDirection) {
        quizManager.showExplanation = false
        
        switch direction {
        case .next:
            quizManager.nextQuestion()
        case .previous:
            quizManager.previousQuestion()
        }
    }

    enum QuestionDirection {
        case next, previous
    }
    
    private func quizCard(quiz: Quiz) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // Quiz title and difficulty
            HStack {
                Text(quiz.topic)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(AppColors.textColor)
                
                Spacer()
                
                // Difficulty indicator
                HStack(spacing: 2) {
                    ForEach(0..<3) { i in
                        Circle()
                            .fill(i < quiz.difficultyLevel ? noteColor : Color.gray.opacity(0.3))
                            .frame(width: 8, height: 8)
                    }
                }
            }
            
            Divider()
            
            // Quiz details
            HStack {
                // Question count
                Label("\(quiz.questions.count) questions", systemImage: "list.bullet")
                
                Spacer()
                
                // Time limit if available
                if let timeLimit = quiz.timeLimit {
                    Label("\(Int(timeLimit)/60) min", systemImage: "clock")
                }
            }
            .font(.system(size: 14))
            .foregroundColor(.secondary)
        }
        .padding(16)
        .background(Color.white)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
    }
    
    // MARK: - Quiz Intro View
    private var quizIntroView: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Back button
            Button(action: {
                quizManager.currentQuiz = nil
            }) {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                    Text("Back to Quizzes")
                }
                .font(.system(size: 16))
                .foregroundColor(noteColor)
            }
            
            // Quiz header
            VStack(alignment: .leading, spacing: 10) {
                Text("Ready for a quick test?")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(AppColors.textColor)
                
                Text("Test your knowledge of \(quizManager.currentQuiz?.topic ?? "this topic") with this quiz.")
                    .font(.system(size: 16))
                    .foregroundColor(.secondary)
                    .lineSpacing(4)
            }
            
            if let quiz = quizManager.currentQuiz {
                // Quiz info
                VStack(alignment: .leading, spacing: 16) {
                    quizInfoRow(title: "Topic", value: quiz.topic)
                    quizInfoRow(title: "Questions", value: "\(quiz.questions.count)")
                    quizInfoRow(
                        title: "Difficulty",
                        value: String(repeating: "●", count: quiz.difficultyLevel),
                        valueColor: noteColor
                    )
                    
                    if let timeLimit = quiz.timeLimit {
                        quizInfoRow(title: "Time Limit", value: formatTimeLimit(timeLimit))
                    }
                }
                .padding(16)
                .background(Color.white)
                .cornerRadius(16)
                .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
                
                Spacer()
                
                // Start button
                Button(action: {
                    quizManager.startNewQuiz()
                }) {
                    Text("Start Quiz")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            LinearGradient(
                                gradient: Gradient(colors: [noteColor, noteColor.opacity(0.85)]),
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .cornerRadius(12)
                        .shadow(color: noteColor.opacity(0.3), radius: 6, x: 0, y: 3)
                }
            }
        }
        .padding(20)
    }
    
    // MARK: - Active Quiz View
    private func activeQuizView(question: QuizQuestion) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            // Progress and time
            HStack {
                // Progress indicator
                VStack(alignment: .leading, spacing: 8) {
                    Text("Question \(quizManager.currentQuestionIndex + 1)/\(quizManager.currentQuiz?.questions.count ?? 0)")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                    
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Rectangle()
                                .fill(Color.gray.opacity(0.2))
                                .frame(height: 6)
                                .cornerRadius(3)
                            
                            Rectangle()
                                .fill(noteColor)
                                .frame(width: geometry.size.width * quizManager.progress, height: 6)
                                .cornerRadius(3)
                        }
                    }
                    .frame(height: 6)
                }
                
                Spacer()
                
                // Timer (if applicable)
                if let timeRemaining = quizManager.timeRemaining {
                    HStack(spacing: 4) {
                        Image(systemName: "clock")
                            .font(.system(size: 14))
                        
                        Text(formatTime(timeRemaining))
                            .font(.system(size: 16, weight: .medium))
                    }
                    .foregroundColor(timeRemaining < 30 ? .red : .secondary)
                }
            }
            
            // Question
            VStack(alignment: .leading, spacing: 12) {
                Text(question.questionText)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(AppColors.textColor)
                    .lineSpacing(4)
                
                if let image = question.imageUrl {
                    AsyncImage(url: URL(string: image))
                }
            }
            .padding(.vertical, 12)
            
            // Answer options
            ForEach(0..<question.options.count, id: \.self) { index in
                Button(action: {
                    selectAnswer(index)
                    
                }) {
                    HStack(spacing: 12) {
                        // Option identifier (A, B, C, D)
                        Text(String(["A", "B", "C", "D", "E"][index]))
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 30, height: 30)
                            .background(answerBackgroundColor(for: index))
                            .cornerRadius(15)
                        
                        // Option text
                        Text(question.options[index])
                            .font(.system(size: 16))
                            .foregroundColor(AppColors.textColor)
                            .lineLimit(3)
                            .multilineTextAlignment(.leading)
                        
                        Spacer()
                        
                        // Check/X mark for selected answer
                        if let selectedIndex = question.selectedAnswerIndex, selectedIndex == index {
                            Image(systemName: selectedIndex == question.correctAnswerIndex ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundColor(selectedIndex == question.correctAnswerIndex ? .green : .red)
                                .font(.system(size: 16))
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(optionBorderColor(for: index), lineWidth: 2)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(Color.white)
                            )
                    )
                }
                .disabled(question.selectedAnswerIndex != nil)
            }
            
            // Explanation (when an answer has been selected)
            if quizManager.showExplanation, let selectedAnswerIndex = question.selectedAnswerIndex {
                VStack(alignment: .leading, spacing: 10) {
                    Text(selectedAnswerIndex == question.correctAnswerIndex ? "Correct!" : "Not quite right")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(selectedAnswerIndex == question.correctAnswerIndex ? .green : .red)
                    
                    Text(question.explanation)
                        .font(.system(size: 15))
                        .foregroundColor(.secondary)
                        .lineSpacing(4)
                }
                .padding(16)
                .background(Color.white)
                .cornerRadius(12)
                .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
            }
            
            Spacer()
            
            // Navigation buttons
            HStack(spacing: 12) {
                // Previous button
                Button(action: {
                    moveToQuestion(.previous)
                }) {
                    HStack {
                        Image(systemName: "chevron.left")
                        Text("Previous")
                    }
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(quizManager.currentQuestionIndex > 0 ? noteColor : .gray)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color.white)
                    .cornerRadius(10)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                    )
                }
                .disabled(quizManager.currentQuestionIndex == 0)
                
                // Next/Skip button
                Button(action: {
                    if quizManager.currentQuestionIndex < (quizManager.currentQuiz?.questions.count ?? 0) - 1 {
                        moveToQuestion(.next)
                    } else {
                        quizManager.endQuiz()
                    }
                }) {
                    HStack {
                        Text(question.selectedAnswerIndex == nil ? "Skip" :
                             (quizManager.currentQuestionIndex < (quizManager.currentQuiz?.questions.count ?? 0) - 1 ? "Next" : "Finish"))
                        Image(systemName: "chevron.right")
                    }
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(noteColor)
                    .cornerRadius(10)
                }
            }
        }
        .padding(20)
        .animation(.easeInOut, value: quizManager.showExplanation)
    }
    
    // MARK: - Quiz Results View
    private var quizResultsView: some View {
        VStack(alignment: .leading, spacing: 24) {
            // Results header
            VStack(alignment: .leading, spacing: 8) {
                Text("Quiz Results")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(AppColors.textColor)
                
                Text("Here's how you did on the quantum physics quiz")
                    .font(.system(size: 16))
                    .foregroundColor(.secondary)
            }
            
            // Score circle
            HStack {
                Spacer()
                
                ZStack {
                    Circle()
                        .stroke(Color.gray.opacity(0.2), lineWidth: 12)
                        .frame(width: 160, height: 160)
                    
                    Circle()
                        .trim(from: 0, to: CGFloat(quizManager.quizResults.percentageCorrect / 100))
                        .stroke(
                            scoreColor(percentage: quizManager.quizResults.percentageCorrect),
                            style: StrokeStyle(lineWidth: 12, lineCap: .round)
                        )
                        .frame(width: 160, height: 160)
                        .rotationEffect(.degrees(-90))
                    
                    VStack(spacing: 4) {
                        Text("\(quizManager.quizResults.score)%")
                            .font(.system(size: 36, weight: .bold))
                            .foregroundColor(AppColors.textColor)
                        
                        Text("\(quizManager.quizResults.correctAnswers)/\(quizManager.quizResults.totalQuestions) correct")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                    }
                }
                
                Spacer()
            }
            .padding(.vertical, 20)
            
            // Stats
            VStack(spacing: 16) {
                resultStatRow(title: "Time Taken", value: formatTime(quizManager.quizResults.timeTaken))
                resultStatRow(title: "Correct Answers", value: "\(quizManager.quizResults.correctAnswers)")
                resultStatRow(title: "Incorrect Answers", value: "\(quizManager.quizResults.totalQuestions - quizManager.quizResults.correctAnswers - quizManager.quizResults.unansweredQuestions)")
                
                if quizManager.quizResults.unansweredQuestions > 0 {
                    resultStatRow(title: "Skipped Questions", value: "\(quizManager.quizResults.unansweredQuestions)")
                }
            }
            .padding(16)
            .background(Color.white)
            .cornerRadius(16)
            .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
            
            // Feedback
            Text(resultFeedback())
                .font(.system(size: 16))
                .foregroundColor(.secondary)
                .lineSpacing(4)
                .padding(16)
                .background(Color.white)
                .cornerRadius(16)
                .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
            
            Spacer()
            
            // Action buttons
            HStack(spacing: 12) {
                Button(action: {
                    quizManager.startNewQuiz()
                }) {
                    Text("Try Again")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(noteColor)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color.white)
                        .cornerRadius(12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(noteColor, lineWidth: 2)
                        )
                }
                
                Button(action: {
                    Task {
                        guard let userId = supabase.auth.currentUser?.id else {
                            print("User not logged in – cannot save results.")
                            return
                        }

                        do {
                            try await quizManager.saveQuizResults(userId: userId)
                            quizManager.isQuizCompleted = false
                            quizManager.isQuizActive = false
                        } catch {
                            print("Failed to save quiz results: \(error)")
                        }
                    }
                }) {
                    Text("Save Results")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(noteColor)
                        .cornerRadius(12)
                }
            }
        }
        .padding(20)
    }
    
    // MARK: - Helper Methods
    func selectAnswer(_ index: Int) {
        quizManager.selectAnswer(questionIndex: quizManager.currentQuestionIndex, answerIndex: index)
        
        // Show explanation after a short delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            withAnimation(.easeInOut(duration: 0.3)) {
                quizManager.showExplanation = true
            }
        }
    }
    
    private func answerBackgroundColor(for index: Int) -> Color {
        guard let question = quizManager.currentQuestion, let selectedIndex = question.selectedAnswerIndex else {
            return noteColor.opacity(0.7)
        }
        
        if index == selectedIndex {
            return selectedIndex == question.correctAnswerIndex ? .green : .red
        } else if index == question.correctAnswerIndex {
            return .green.opacity(0.8)
        }
        
        return Color.gray.opacity(0.4)
    }
    
    private func optionBorderColor(for index: Int) -> Color {
        guard let question = quizManager.currentQuestion, let selectedIndex = question.selectedAnswerIndex else {
            return Color.gray.opacity(0.3)
        }
        
        if index == selectedIndex {
            return selectedIndex == question.correctAnswerIndex ? .green : .red
        } else if index == question.correctAnswerIndex {
            return .green
        }
        
        return Color.gray.opacity(0.3)
    }
    
    private func quizInfoRow(title: String, value: String, valueColor: Color = AppColors.textColor) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 16))
                .foregroundColor(.secondary)
            
            Spacer()
            
            Text(value)
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(valueColor)
        }
    }
    
    private func resultStatRow(title: String, value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 16))
                .foregroundColor(.secondary)
            
            Spacer()
            
            Text(value)
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(AppColors.textColor)
        }
    }
    
    private func scoreColor(percentage: Double) -> Color {
        if percentage >= 80 {
            return .green
        } else if percentage >= 60 {
            return .orange
        } else {
            return .red
        }
    }
    
    private func resultFeedback() -> String {
        let score = quizManager.quizResults.score
        
        if score >= 90 {
            return "Outstanding! You've mastered quantum physics concepts. Consider exploring even more advanced topics."
        } else if score >= 80 {
            return "Great job! You have a strong understanding of quantum physics. A little more study on the questions you missed will make you an expert."
        } else if score >= 70 {
            return "Good work! You're on the right track with your quantum physics knowledge. Review the topics you missed to strengthen your understanding."
        } else if score >= 50 {
            return "You're making progress! Some concepts are clear, but others need more attention. Try creating flashcards for the topics you missed."
        } else {
            return "This is a challenging topic! Don't worry - review the fundamentals and try again. Consider using the simplified explanations tab to build your knowledge."
        }
    }
    
    private func formatTime(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds) / 60
        let remainingSeconds = Int(seconds) % 60
        return String(format: "%02d:%02d", minutes, remainingSeconds)
    }
    
    private func formatTimeLimit(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds) / 60
        return "\(minutes) minutes"
    }
}


struct QuizAttempt: Codable, Identifiable {
    let id: UUID
    let quizId: UUID
    let userId: UUID
    let totalQuestions: Int
    let correctAnswers: Int
    let timeTakenSeconds: Double?
    let unansweredQuestions: Int?
    let scorePercentage: Int
    let attemptedAt: Date?
    var quizTopic: String? // Will be filled in separately
    
    enum CodingKeys: String, CodingKey {
        case id
        case quizId = "quiz_id"
        case userId = "user_id"
        case totalQuestions = "total_questions"
        case correctAnswers = "correct_answers"
        case timeTakenSeconds = "time_taken_seconds"
        case unansweredQuestions = "unanswered_questions"
        case scorePercentage = "score_percentage"
        case attemptedAt = "attempted_at"
    }
}

extension Array {
    func asyncMap<T>(_ transform: (Element) async throws -> T) async rethrows -> [T] {
        var result: [T] = []
        for element in self {
            try await result.append(transform(element))
        }
        return result
    }
}

struct QuizAttemptAnswer: Encodable {
    let quiz_attempt_id: String
    let question_id: String
    let selected_answer_index: Int?
    let is_correct: Bool?
}

struct QuizInsert: Encodable {
    let id: String
    let user_id: String
    let topic: String
    let difficulty_level: Int
    let time_limit_seconds: TimeInterval?
    let note_id: String?
}

struct QuizQuestionInsert: Encodable {
    let quiz_id: String
    let question_text: String
    let options: [String]
    let correct_answer_index: Int
    let explanation: String
    let difficulty: Int
    let question_order: Int?
    let image_url: String?
}
