//
//  FlashCard.swift
//  Nerdly
//
//  Created by Fort on 18/05/2025.
//

import Foundation
import SwiftUI
import Combine

struct FlashcardTabView: View {
    @ObservedObject var flashcardManager: FlashcardManager
    let noteColor: Color
    
    @State private var showCategories = false
    @State private var showDifficulties = false
    
    var body: some View {
        if flashcardManager.isLoading {
            loadingView
        } else if flashcardManager.isStudyModeActive {
            studyModeView
        } else {
            flashcardDashboardView
        }
    }
    
    // MARK: - Loading View
    private var loadingView: some View {
        VStack(spacing: 20) {
            ProgressView()
                .scaleEffect(1.5)
            
            Text("Loading flashcards...")
                .font(.system(size: 16))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(20)
    }
    
    // MARK: - Flashcard Dashboard View
    private var flashcardDashboardView: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Header
            VStack(alignment: .leading, spacing: 10) {
                Text("Flashcards")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(AppColors.textColor)
                
                Text("Review key concepts with spaced repetition")
                    .font(.system(size: 16))
                    .foregroundColor(.secondary)
                    .lineSpacing(4)
            }
            
            if flashcardManager.flashcards.isEmpty {
                emptyStateView
            } else {
                // Stats section
                HStack(spacing: 12) {
                    statsCard(
                        title: "Total Cards",
                        value: "\(flashcardManager.flashcards.count)",
                        icon: "rectangle.stack.fill"
                    )
                    
                    statsCard(
                        title: "Need Review",
                        value: "\(flashcardManager.cardsNeedingReview.count)",
                        icon: "clock.fill",
                        highlighted: !flashcardManager.cardsNeedingReview.isEmpty
                    )
                }
                
                // Study mode options
                VStack(alignment: .leading, spacing: 16) {
                    Text("Study Options")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(AppColors.textColor)
                    
                    VStack(spacing: 12) {
                        // Study all cards button
                        studyButton(
                            title: "Study All Cards",
                            subtitle: "\(flashcardManager.flashcards.count) cards",
                            icon: "rectangle.stack.fill"
                        ) {
                            flashcardManager.startStudySession()
                        }
                        
                        // Review needed button
                        let needReviewCount = flashcardManager.cardsNeedingReview.count
                        if needReviewCount > 0 {
                            studyButton(
                                title: "Review Needed",
                                subtitle: "\(needReviewCount) cards",
                                icon: "clock.fill",
                                highlighted: true
                            ) {
                                flashcardManager.startStudySession(mode: .needsReview)
                            }
                        }
                        
                        // Categories button
                        studyButton(
                            title: "Study by Category",
                            subtitle: "\(flashcardManager.categories.count) categories",
                            icon: "folder.fill"
                        ) {
                            showCategories = true
                        }
                        
                        // Difficulty levels button
                        studyButton(
                            title: "Study by Difficulty",
                            subtitle: "\(FlashcardDifficulty.allCases.count) levels",
                            icon: "chart.bar.fill"
                        ) {
                            showDifficulties = true
                        }
                    }
                }
            }
        }
        .padding(20)
        // Categories sheet
        .sheet(isPresented: $showCategories) {
            NavigationView {
                categorySelectionView
                    .navigationBarTitle("Select Category", displayMode: .inline)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Done") {
                                showCategories = false
                            }
                        }
                    }
            }
        }
        // Difficulties sheet
        .sheet(isPresented: $showDifficulties) {
            NavigationView {
                difficultySelectionView
                    .navigationBarTitle("Select Difficulty", displayMode: .inline)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Done") {
                                showDifficulties = false
                            }
                        }
                    }
            }
        }
    }
    
    // MARK: - Study Mode View
    private var studyModeView: some View {
        VStack(spacing: 20) {
            // Progress header
            HStack {
                Button(action: {
                    flashcardManager.endStudySession()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "xmark")
                        Text("End Session")
                    }
                    .font(.system(size: 16))
                    .foregroundColor(.secondary)
                }
                
                Spacer()
                
                Text("\(flashcardManager.studyProgress.totalReviewed)/\(flashcardManager.filteredCards.count)")
                    .font(.system(size: 16))
                    .foregroundColor(.secondary)
            }
            
            // Flashcard
            if let currentCard = flashcardManager.currentCard {
                enhanced3DFlashcardView(card: currentCard)
            }
            
            // Response buttons
            if let currentCard = flashcardManager.currentCard {
                VStack(spacing: 12) {
                    if currentCard.isRevealed {
                        // Show response buttons after reveal
                        HStack(spacing: 12) {
                            responseButton(
                                title: "Incorrect",
                                icon: "xmark",
                                color: .red
                            ) {
                                flashcardManager.respondToCard(.incorrect)
                            }
                            
                            responseButton(
                                title: "Correct",
                                icon: "checkmark",
                                color: .green
                            ) {
                                flashcardManager.respondToCard(.correct)
                            }
                        }
                    } else {
                        // Show reveal button
                        Button(action: {
                            flashcardManager.revealAnswer()
                        }) {
                            Text("Reveal Answer")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(AppColors.primaryColor)
                                .cornerRadius(12)
                        }
                        
                        // Skip button
                        Button(action: {
                            flashcardManager.respondToCard(.skipped)
                        }) {
                            Text("Skip")
                                .font(.system(size: 16))
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            
            Spacer()
            
            // Study progress
            if flashcardManager.studyProgress.totalReviewed > 0 {
                studyProgressView
                    .padding(.top, 20)
            }
        }
        .padding(20)
    }
    
    // MARK: - Helper Views
    private func statsCard(title: String, value: String, icon: String, highlighted: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 14))
                Text(title)
                    .font(.system(size: 14))
            }
            .foregroundColor(highlighted ? AppColors.primaryColor : .secondary)
            
            Text(value)
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(highlighted ? AppColors.primaryColor : AppColors.textColor)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.white)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
    }
    
    private func studyButton(title: String, subtitle: String, icon: String, highlighted: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 20))
                    .foregroundColor(highlighted ? .white : AppColors.primaryColor)
                    .frame(width: 40, height: 40)
                    .background(
                        highlighted ? AppColors.primaryColor : AppColors.primaryColor.opacity(0.1)
                    )
                    .cornerRadius(12)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(AppColors.textColor)
                    
                    Text(subtitle)
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
            }
            .padding(12)
            .background(Color.white)
            .cornerRadius(12)
            .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
        }
    }
    
    private func flashcardSide(content: String, isAnswer: Bool, card: Flashcard) -> some View {
        ZStack {
            // Card background
            RoundedRectangle(cornerRadius: 20)
                .fill(
                    LinearGradient(
                        gradient: Gradient(colors: [
                            Color.white,
                            Color.white.opacity(0.95)
                        ]),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: Color.black.opacity(0.15), radius: 15, x: 0, y: 8)
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(
                            LinearGradient(
                                gradient: Gradient(colors: [
                                    AppColors.primaryColor.opacity(0.3),
                                    AppColors.primaryColor.opacity(0.1)
                                ]),
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 2
                        )
                )
            
            VStack(spacing: 16) {
                // Header with difficulty and category
                HStack {
                    // Difficulty indicator
                    Label(
                        card.difficulty.rawValue,
                        systemImage: card.difficulty.icon
                    )
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(card.difficulty.color)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        Capsule()
                            .fill(card.difficulty.color.opacity(0.15))
                    )
                    
                    Spacer()
                    
                    // Category
                    Text(card.category)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(Color.gray.opacity(0.1))
                        )
                }
                
                Spacer()
                
                // Card type indicator
                HStack {
                    Image(systemName: isAnswer ? "lightbulb.fill" : "questionmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundColor(isAnswer ? .orange : AppColors.primaryColor)
                    
                    Text(isAnswer ? "Answer" : "Question")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(isAnswer ? .orange : AppColors.primaryColor)
                    
                    Spacer()
                }
                .padding(.horizontal, 4)
                
                // Main content
                Text(content)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(AppColors.textColor)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
                    .minimumScaleFactor(0.6)
                    .lineSpacing(4)
                
                Spacer()
                
                // Stats section (only show on answer side)
                if isAnswer {
                    Divider()
                        .padding(.horizontal, 20)
                    
                    HStack(spacing: 20) {
                        statsLabel(
                            value: "\(card.correctAnswersCount)",
                            title: "Correct",
                            color: .green
                        )
                        
                        statsLabel(
                            value: "\(card.totalAttemptsCount - card.correctAnswersCount)",
                            title: "Incorrect",
                            color: .red
                        )
                        
                        statsLabel(
                            value: "\(Int(card.accuracy * 100))%",
                            title: "Accuracy",
                            color: AppColors.primaryColor
                        )
                    }
                    .padding(.bottom, 8)
                } else {
                    // Show a hint about flipping on the question side
                    HStack {
                        Image(systemName: "hand.tap.fill")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary.opacity(0.7))
                        
                        Text("Tap 'Reveal Answer' to flip")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary.opacity(0.7))
                    }
                    .padding(.bottom, 8)
                }
            }
            .padding(24)
        }
    }

    // Alternative implementation with true 3D flip effect
    private func enhanced3DFlashcardView(card: Flashcard) -> some View {
        VStack {
            ZStack {
                // Back side (Answer) - rendered first so it appears behind
                flashcardSide(content: card.backText, isAnswer: true, card: card)
                    .rotation3DEffect(
                        .degrees(card.isRevealed ? 0 : 180),
                        axis: (x: 0, y: 1, z: 0)
                    )
                    .opacity(card.isRevealed ? 1 : 0)
                
                // Front side (Question)
                flashcardSide(content: card.frontText, isAnswer: false, card: card)
                    .rotation3DEffect(
                        .degrees(card.isRevealed ? -180 : 0),
                        axis: (x: 0, y: 1, z: 0)
                    )
                    .opacity(card.isRevealed ? 0 : 1)
            }
            .frame(height: 400)
            .animation(.easeInOut(duration: 0.8), value: card.isRevealed)
        }
    }
    
    private func statsLabel(value: String, title: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(color)
            
            Text(title)
                .font(.system(size: 12))
                .foregroundColor(.secondary)
        }
    }
    
    private func responseButton(title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Image(systemName: icon)
                Text(title)
            }
            .font(.system(size: 17, weight: .semibold))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(color)
            .cornerRadius(12)
        }
    }
    
    private var studyProgressView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Session Progress")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(AppColors.textColor)
            
            HStack(spacing: 20) {
                progressStat(
                    value: flashcardManager.studyProgress.correctAnswers,
                    total: flashcardManager.studyProgress.totalReviewed,
                    title: "Correct",
                    color: .green
                )
                
                progressStat(
                    value: flashcardManager.studyProgress.incorrectAnswers,
                    total: flashcardManager.studyProgress.totalReviewed,
                    title: "Incorrect",
                    color: .red
                )
                
                if flashcardManager.studyProgress.skippedCards > 0 {
                    progressStat(
                        value: flashcardManager.studyProgress.skippedCards,
                        total: flashcardManager.filteredCards.count,
                        title: "Skipped",
                        color: .orange
                    )
                }
            }
        }
        .padding(16)
        .background(Color.white)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
    }
    
    private func progressStat(value: Int, total: Int, title: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 14))
                .foregroundColor(.secondary)
            
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(value)")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(color)
                
                Text("/\(total)")
                    .font(.system(size: 16))
                    .foregroundColor(.secondary)
            }
        }
    }
    
    // MARK: - Category Selection View
    private var categorySelectionView: some View {
        List {
            ForEach(flashcardManager.categories, id: \.self) { category in
                let cardsInCategory = flashcardManager.flashcards.filter { $0.category == category }.count
                
                Button(action: {
                    flashcardManager.filterByCategory(category)
                    flashcardManager.startStudySession(mode: .byCategory(category))
                    showCategories = false
                }) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(category)
                                .font(.system(size: 16))
                                .foregroundColor(AppColors.textColor)
                            
                            Text("\(cardsInCategory) cards")
                                .font(.system(size: 14))
                                .foregroundColor(.secondary)
                        }
                        
                        Spacer()
                        
                        Image(systemName: "chevron.right")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                    }
                }
            }
        }
    }
    
    // MARK: - Difficulty Selection View
    private var difficultySelectionView: some View {
        List {
            ForEach(FlashcardDifficulty.allCases, id: \.self) { difficulty in
                let cardsWithDifficulty = flashcardManager.flashcards.filter { $0.difficulty == difficulty }.count
                
                Button(action: {
                    flashcardManager.filterByDifficulty(difficulty)
                    flashcardManager.startStudySession(mode: .byDifficulty(difficulty))
                    showDifficulties = false
                }) {
                    HStack {
                        Label(
                            title: { Text(difficulty.rawValue) },
                            icon: { Image(systemName: difficulty.icon) }
                        )
                        .font(.system(size: 16))
                        .foregroundColor(difficulty.color)
                        
                        Spacer()
                        
                        Text("\(cardsWithDifficulty) cards")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                        
                        Image(systemName: "chevron.right")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                    }
                }
            }
        }
    }
    
    // MARK: - Empty State View
    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Image(systemName: "questionmark.square.dashed")
                .font(.system(size: 50))
                .foregroundColor(.gray.opacity(0.5))
            
            Text("No flashcards available")
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(AppColors.textColor)
            
            Text("Create flashcards from this note to start studying")
                .font(.system(size: 16))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            
            Button(action: {
                if let noteId = flashcardManager.noteId {
                    flashcardManager.generateFlashcardsFromNote(noteId: noteId)
                        .sink(
                            receiveCompletion: { completion in
                                if case .failure(let error) = completion {
                                    print("Error generating flashcards: \(error)")
                                }
                            },
                            receiveValue: { flashcards in
                                print("Generated \(flashcards.count) flashcards")
                                flashcardManager.loadFlashcards(noteId: noteId)
                            }
                        )
                        .store(in: &flashcardManager.cancellables)
                }
            }) {
                HStack {
                    Image(systemName: "plus")
                    Text("Generate Flashcards")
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
            .disabled(flashcardManager.isLoading || flashcardManager.noteId == nil)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(Color.white)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
    }
}


struct Flashcard: Identifiable, Codable {
    let id: UUID
    let note_id: UUID?
    let user_id: UUID?
    let frontText: String
    let backText: String
    let difficulty: FlashcardDifficulty
    let category: String
    var isRevealed: Bool = false
    var lastReviewedAt: Date?
    var correctAnswersCount: Int = 0
    var totalAttemptsCount: Int = 0

    var accuracy: Double {
        guard totalAttemptsCount > 0 else { return 0.0 }
        return Double(correctAnswersCount) / Double(totalAttemptsCount)
    }

    var needsReview: Bool {
        guard let lastReviewed = lastReviewedAt else { return true }
        let daysSinceReview = Calendar.current.dateComponents([.day], from: lastReviewed, to: Date()).day ?? 0

        switch difficulty {
        case .easy: return daysSinceReview >= 7
        case .medium: return daysSinceReview >= 3
        case .hard: return daysSinceReview >= 1
        }
    }
    
    // Add initializers to fix the missing parameter issue
    init(id: UUID = UUID(), note_id: UUID? = nil, user_id: UUID? = nil, frontText: String, backText: String, difficulty: FlashcardDifficulty, category: String, isRevealed: Bool = false, lastReviewedAt: Date? = nil, correctAnswersCount: Int = 0, totalAttemptsCount: Int = 0) {
        self.id = id
        self.note_id = note_id
        self.user_id = user_id
        self.frontText = frontText
        self.backText = backText
        self.difficulty = difficulty
        self.category = category
        self.isRevealed = isRevealed
        self.lastReviewedAt = lastReviewedAt
        self.correctAnswersCount = correctAnswersCount
        self.totalAttemptsCount = totalAttemptsCount
    }
}

enum FlashcardDifficulty: String, CaseIterable, Codable {
    case easy = "Easy"
    case medium = "Medium"
    case hard = "Hard"
    
    var color: Color {
        switch self {
        case .easy:
            return .green
        case .medium:
            return .orange
        case .hard:
            return .red
        }
    }
    
    var icon: String {
        switch self {
        case .easy:
            return "leaf.fill"
        case .medium:
            return "flame.fill"
        case .hard:
            return "bolt.fill"
        }
    }
}

enum StudyMode {
    case all
    case needsReview
    case byDifficulty(FlashcardDifficulty)
    case byCategory(String)
}

enum CardResponse {
    case correct
    case incorrect
    case skipped
}


// MARK: - FlashcardManager
class FlashcardManager: ObservableObject {
    @Published var flashcards: [Flashcard] = []
    @Published var currentCardIndex: Int = 0
    @Published var studyMode: StudyMode = .all
    @Published var isStudyModeActive: Bool = false
    @Published var studyProgress: StudyProgress = StudyProgress()
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?
    
    @Published var currentIndex: Int = 0
    
    var filteredCards: [Flashcard] = []
    var cancellables = Set<AnyCancellable>()
    private let supabase = SupabaseManager.shared.client
    var noteId: UUID?
    
    var currentCard: Flashcard? {
        guard currentCardIndex < filteredCards.count else { return nil }
        return filteredCards[currentCardIndex]
    }
    
    var categories: [String] {
        Array(Set(flashcards.map { $0.category })).sorted()
    }
    
    var cardsNeedingReview: [Flashcard] {
        flashcards.filter { $0.needsReview }
    }
    
    // MARK: - Initialization
    init(noteId: UUID? = nil) {
        self.noteId = noteId
        loadFlashcards()
    }
    
    // MARK: - Data Loading
//    func loadFlashcards() {
//        isLoading = true
//        errorMessage = nil
//
//        supabaseService.fetchFlashcards(noteId: noteId)
//            .receive(on: DispatchQueue.main)
//            .sink(
//                receiveCompletion: { [weak self] completion in
//                    self?.isLoading = false
//
//                    if case .failure(let error) = completion {
//                        self?.errorMessage = "Failed to load flashcards: \(error.localizedDescription)"
//                        print("Error loading flashcards: \(error)")
//                    }
//                },
//                receiveValue: { [weak self] flashcards in
//                    self?.flashcards = flashcards
//                    self?.updateFilteredCards()
//                }
//            )
//            .store(in: &cancellables)
//    }
    
    func fetchFlashcards(noteId: UUID? = nil) -> AnyPublisher<[Flashcard], Error> {
        return Future<[Flashcard], Error> { [weak self] promise in
            guard let self = self else {
                promise(.failure(NSError(domain: "SupabaseService", code: 0, userInfo: [NSLocalizedDescriptionKey: "Self is nil"])))
                return
            }
            
            Task {
                do {
                    var query = self.supabase.from("flashcards").select()
                    
                    if let noteId = noteId {
                        query = query.eq("note_id", value: noteId.uuidString)
                    }
                    
                    let response: [DatabaseFlashcard] = try await query
                        .order("created_at", ascending: false)
                        .execute()
                        .value
                    
                    let flashcards = response.map { $0.toAppFlashcard() }
                    promise(.success(flashcards))
                } catch {
                    print("Error fetching flashcards: \(error)")
                    promise(.failure(error))
                }
            }
        }.eraseToAnyPublisher()
    }
    
    func loadFlashcards(noteId: UUID? = nil) {
            isLoading = true
            errorMessage = nil
            
            fetchFlashcards(noteId: noteId)
                .receive(on: DispatchQueue.main)
                .sink(
                    receiveCompletion: { [weak self] completion in
                        self?.isLoading = false
                        
                        if case .failure(let error) = completion {
                            self?.errorMessage = "Failed to load flashcards: \(error.localizedDescription)"
                            print("Error loading flashcards: \(error)")
                        }
                    },
                    receiveValue: { [weak self] flashcards in
                        self?.flashcards = flashcards
                        self?.resetStudySession()
                    }
                )
                .store(in: &cancellables)
        }
    
    func resetStudySession() {
            studyProgress = StudyProgress()
            currentIndex = 0
            
            // Randomize cards for study
            flashcards.shuffle()
        }
    
    // MARK: - Study Mode Management
    func startStudySession(mode: StudyMode = .all) {
        studyMode = mode
        isStudyModeActive = true
        currentCardIndex = 0
        studyProgress = StudyProgress()
        updateFilteredCards()
        
        // Reset revealed state for all cards
        for i in 0..<filteredCards.count {
            filteredCards[i].isRevealed = false
        }
    }
    
    func endStudySession() {
        isStudyModeActive = false
        studyProgress = StudyProgress()
        updateFilteredCards()
    }
    
    func nextCard() {
        if currentCardIndex < filteredCards.count - 1 {
            currentCardIndex += 1
            resetCurrentCardState()
        } else {
            // Session completed
            completeStudySession()
        }
    }
    
    func previousCard() {
        if currentCardIndex > 0 {
            currentCardIndex -= 1
            resetCurrentCardState()
        }
    }
    
    func revealAnswer() {
        guard currentCardIndex < filteredCards.count else { return }
        
        // Update just the filtered card's revealed state
        filteredCards[currentCardIndex].isRevealed = true
        
        // Notify listeners of change
        objectWillChange.send()
    }
    
    func respondToCard(_ response: CardResponse) {
        guard let currentCard = self.currentCard else { return }
        
        // Track the response locally for the study session
        switch response {
        case .correct:
            studyProgress.correctAnswers += 1
            studyProgress.totalReviewed += 1
            
            // Update the card in Supabase
            updateFlashcardReviewStatus(flashcardId: currentCard.id, isCorrect: true)
                .sink(
                    receiveCompletion: { completion in
                        if case .failure(let error) = completion {
                            print("Error updating flashcard: \(error)")
                        }
                    },
                    receiveValue: { _ in }
                )
                .store(in: &cancellables)
            
        case .incorrect:
            studyProgress.incorrectAnswers += 1
            studyProgress.totalReviewed += 1
            
            // Update the card in Supabase
            updateFlashcardReviewStatus(flashcardId: currentCard.id, isCorrect: false)
                .sink(
                    receiveCompletion: { completion in
                        if case .failure(let error) = completion {
                            print("Error updating flashcard: \(error)")
                        }
                    },
                    receiveValue: { _ in }
                )
                .store(in: &cancellables)
            
        case .skipped:
            studyProgress.skippedCards += 1
        }
        
        nextCard()
    }
    
    func updateFlashcardReviewStatus(flashcardId: UUID, isCorrect: Bool) -> AnyPublisher<Void, Error> {
        return Future<Void, Error> { [weak self] promise in
            guard let self = self else {
                promise(.failure(NSError(domain: "SupabaseService", code: 0, userInfo: [NSLocalizedDescriptionKey: "Self is nil"])))
                return
            }

            Task {
                do {
                    // Fetch the current flashcard
                    let response: [DatabaseFlashcard] = try await self.supabase.from("flashcards")
                        .select()
                        .eq("id", value: flashcardId.uuidString)
                        .execute()
                        .value

                    guard let flashcard = response.first else {
                        throw NSError(domain: "SupabaseService", code: 1, userInfo: [NSLocalizedDescriptionKey: "Flashcard not found"])
                    }

                    // Prepare update values
                    let totalAttempts = (flashcard.total_attempts_count ?? 0) + 1
                    let correctAnswers = isCorrect ? (flashcard.correct_answers_count ?? 0) + 1 : (flashcard.correct_answers_count ?? 0)

                    // Create an Encodable update payload
                    struct FlashcardUpdatePayload: Encodable {
                        let last_reviewed: String
                        let total_attempts_count: Int
                        let correct_answers_count: Int
                    }

                    let updatePayload = FlashcardUpdatePayload(
                        last_reviewed: ISO8601DateFormatter().string(from: Date()),
                        total_attempts_count: totalAttempts,
                        correct_answers_count: correctAnswers
                    )

                    let updateResponse = try await self.supabase.from("flashcards")
                        .update(updatePayload)
                        .eq("id", value: flashcardId.uuidString)
                        .execute()
                    
                    print(updateResponse)
                    print(updateResponse.data)
                    print(updateResponse.value)

                    promise(.success(()))
                } catch {
                    print("Error updating flashcard: \(error)")
                    promise(.failure(error))
                }
            }
        }.eraseToAnyPublisher()
    }
    
    func generateFlashcardsFromNote(noteId: UUID) -> AnyPublisher<[Flashcard], Error> {
        return Future<[Flashcard], Error> { [weak self] promise in
            guard let self = self else {
                promise(.failure(NSError(domain: "supabase", code: 0)))
                return
            }
            
            Task {
                do {
                    // 1. Fetch the note
                    let noteResponse: [DatabaseNote] = try await self.supabase
                        .from("notes")
                        .select()
                        .eq("id", value: noteId.uuidString)
                        .execute()
                        .value
                    
                    guard let note = noteResponse.first else {
                        throw NSError(domain: "supabase", code: 1,
                                    userInfo: [NSLocalizedDescriptionKey: "Note not found"])
                    }
                    
                    // 2. Generate flashcards using OpenAI
                    let generatedFlashcards = await self.generateFlashcardsWithOpenAI(from: note)
                    
                    // 3. Save to database
                    let savedFlashcards = try await self.saveFlashcardsToDatabase(
                        flashcards: generatedFlashcards,
                        noteId: noteId
                    )
                    
                    promise(.success(savedFlashcards))
                    
                } catch {
                    promise(.failure(error))
                }
            }
        }.eraseToAnyPublisher()
    }
    
    private func generateFlashcardsWithOpenAI(from note: DatabaseNote) async -> [FlashcardData] {
        let prompt = """
        Based on the following note content, generate 5-8 educational flashcards. 
        Create questions that test key concepts, definitions, and understanding.
        
        Note Title: \(note.title)
        Content: \(note.summary ?? note.original_text_content)
        
        Return a JSON array with this exact structure:
        [
          {
            "frontText": "Question here",
            "backText": "Answer here",
            "difficulty": "easy|medium|hard",
            "category": "category name"
          }
        ]
        
        Guidelines:
        - Make questions clear and specific
        - Answers should be concise but complete
        - Use appropriate difficulty levels
        - Create meaningful categories based on content
        - Focus on the most important concepts
        """
        
        let body: [String: Any] = [
            "model": "gpt-3.5-turbo",
            "messages": [
                [
                    "role": "system",
                    "content": "You are an educational content creator specializing in creating effective flashcards for learning. Always respond with valid JSON only."
                ],
                [
                    "role": "user",
                    "content": prompt
                ]
            ],
            "max_tokens": 1500,
            "temperature": 0.7
        ]
        
        let response = await makeOpenAIRequest(body: body, json: true)
        return parseFlashcardResponse(response)
    }
    
    private func parseFlashcardResponse(_ response: [String: Any]) -> [FlashcardData] {
        guard let choices = response["choices"] as? [[String: Any]],
              let firstChoice = choices.first,
              let message = firstChoice["message"] as? [String: Any],
              let content = message["content"] as? String else {
            print("Failed to parse OpenAI response structure")
            return []
        }
        
        do {
            let data = content.data(using: .utf8) ?? Data()
            let flashcardArray = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] ?? []
            
            return flashcardArray.compactMap { dict in
                guard let frontText = dict["frontText"] as? String,
                      let backText = dict["backText"] as? String,
                      let difficultyString = dict["difficulty"] as? String,
                      let category = dict["category"] as? String else {
                    return nil
                }
                
                let difficulty = FlashcardDifficulty(rawValue: difficultyString.capitalized) ?? .medium
                
                return FlashcardData(
                    frontText: frontText,
                    backText: backText,
                    difficulty: difficulty,
                    category: category
                )
            }
        } catch {
            print("Failed to parse flashcard JSON: \(error)")
            return []
        }
    }
    
    private func saveFlashcardsToDatabase(flashcards: [FlashcardData], noteId: UUID) async throws -> [Flashcard] {
        var savedFlashcards: [Flashcard] = []
        
        for flashcardData in flashcards {
            let workingFlashcardInsert = DatabaseFlashcard(
                id: UUID(),
                front_text: flashcardData.frontText,
                note_id: noteId,
                user_id: supabase.auth.currentUser?.id,
                back_text: flashcardData.backText,
                difficulty: flashcardData.difficulty.rawValue.lowercased(),
                category: flashcardData.category,
                last_reviewed_at: nil,
                correct_answers_count: nil,
                total_attempts_count: nil
            )
            
            let response: [DatabaseFlashcard] = try await supabase
                .from("flashcards")
                .insert(workingFlashcardInsert)
                .select()
                .execute()
                .value
            
            if let dbFlashcard = response.first {
                savedFlashcards.append(dbFlashcard.toAppFlashcard())
            }
        }
        
        return savedFlashcards
    }

    
    /// Claude via apps-api (OpenAI-shaped request and reply; no API key in the app).
    private func makeOpenAIRequest(body: [String: Any], json: Bool = false) async -> [String: Any] {
        await AppsAPI.chat(body, json: json)
    }
    
    // MARK: - Helper Methods
    private func updateFilteredCards() {
        switch studyMode {
        case .all:
            filteredCards = flashcards
        case .needsReview:
            filteredCards = cardsNeedingReview
        case .byDifficulty(let difficulty):
            filteredCards = flashcards.filter { $0.difficulty == difficulty }
        case .byCategory(let category):
            filteredCards = flashcards.filter { $0.category == category }
        }
        
        // Shuffle for variety
        filteredCards.shuffle()
        
        // Reset index if out of bounds
        if currentCardIndex >= filteredCards.count {
            currentCardIndex = 0
        }
    }
    
    private func resetCurrentCardState() {
        guard currentCardIndex < filteredCards.count else { return }
        filteredCards[currentCardIndex].isRevealed = false
        
        // Notify listeners of change
        objectWillChange.send()
    }
    
    private func completeStudySession() {
        isStudyModeActive = false
        // Could trigger a completion animation or summary view here
    }
    
    // MARK: - Shuffling & Filtering
    func shuffleCards() {
        updateFilteredCards()
    }
    
    func filterByCategory(_ category: String) {
        studyMode = .byCategory(category)
        updateFilteredCards()
    }
    
    func filterByDifficulty(_ difficulty: FlashcardDifficulty) {
        studyMode = .byDifficulty(difficulty)
        updateFilteredCards()
    }
    
    // For testing only - will be removed in production
    func loadSampleFlashcards() {
        print("WARNING: Using sample flashcards instead of database data")
        
        isLoading = true
        
       
            
//        self.flashcards = [
//                Flashcard(
//                    front_text: "What is wave-particle duality?",
//                    back: "The concept that all quantum entities exhibit both wave-like and particle-like properties depending on how they are observed.",
//                    difficulty: .medium,
//                    category: "Fundamental Concepts"
//                ),
//                // Other sample flashcards...
//                Flashcard(
//                    front_text: "What is the observer effect?",
//                    back: "The theory that the act of observing a quantum system changes the system being observed.",
//                    difficulty: .medium,
//                    category: "Fundamental Concepts"
//                )
//            ]
//            
//            // Add some sample review history
//        for i in 0..<(self.flashcards.count ?? 0) {
//                self?.flashcards[i].lastReviewed = Calendar.current.date(byAdding: .day, value: -Int.random(in: 0...10), to: Date())
//                let attempts = Int.random(in: 0...10)
//                let correct = Int.random(in: 0...attempts)
//            self.flashcards[i].totalAttempts = attempts
//            self.flashcards[i].correctAnswers = correct
//            }
//            
//        self.isLoading = false
//        self.updateFilteredCards()
        
    }
}

class FlashcardDebugService {
    static let shared = FlashcardDebugService()
    private let supabase = SupabaseManager.shared.client
    
    /// Fetch the raw JSON response from the flashcards table to debug the structure
    func fetchRawFlashcards(noteId: UUID? = nil) -> AnyPublisher<String, Error> {
        return Future<String, Error> { [weak self] promise in
            guard let self = self else {
                promise(.failure(NSError(domain: "FlashcardDebugService", code: 0, userInfo: [NSLocalizedDescriptionKey: "Self is nil"])))
                return
            }
            
            Task {
                do {
                    var query = self.supabase.from("flashcards").select()
                    
                    if let noteId = noteId {
                        query = query.eq("note_id", value: noteId.uuidString)
                    }
                    
                    // Get the raw JSON response as a String
                    let response = try await query
                        .order("created_at", ascending: false)
                        .execute()
                        
                    let data = response.data
                    
                    if let jsonString = String(data: data, encoding: .utf8) {
                        print("Raw flashcards JSON: \(jsonString)")
                        promise(.success(jsonString))
                    } else {
                        promise(.failure(NSError(domain: "FlashcardDebugService", code: 1, userInfo: [NSLocalizedDescriptionKey: "Unable to decode JSON response"])))
                    }
                } catch {
                    print("Error fetching raw flashcards data: \(error)")
                    promise(.failure(error))
                }
            }
        }.eraseToAnyPublisher()
    }
}



// MARK: - Helper Structs

struct FlashcardData {
    let frontText: String
    let backText: String
    let difficulty: FlashcardDifficulty
    let category: String
}

extension DatabaseFlashcard {
    func toAppFlashcard() -> Flashcard {
        // Fix case-insensitive difficulty parsing
        let difficultyEnum: FlashcardDifficulty
        switch difficulty.lowercased() {
        case "easy":
            difficultyEnum = .easy
        case "medium":
            difficultyEnum = .medium
        case "hard":
            difficultyEnum = .hard
        default:
            difficultyEnum = .medium
        }

        let dateFormatter = ISO8601DateFormatter()
        let reviewedDate = last_reviewed_at.flatMap { dateFormatter.date(from: $0) }

        return Flashcard(
            id: id,
            note_id: note_id,
            user_id: user_id,
            frontText: front_text,
            backText: back_text,
            difficulty: difficultyEnum,
            category: category ?? "",
            lastReviewedAt: reviewedDate,
            correctAnswersCount: correct_answers_count ?? 0,
            totalAttemptsCount: total_attempts_count ?? 0
        )
    }
    
    func toFlashcard() -> Flashcard {
        // Same fix for the other conversion method
        let difficultyEnum: FlashcardDifficulty
        switch difficulty.lowercased() {
        case "easy":
            difficultyEnum = .easy
        case "medium":
            difficultyEnum = .medium
        case "hard":
            difficultyEnum = .hard
        default:
            difficultyEnum = .medium
        }
        
        let lastReviewed = last_reviewed_at.flatMap { ISO8601DateFormatter().date(from: $0) }
        
        return Flashcard(
            id: id,
            note_id: note_id,
            user_id: user_id,
            frontText: front_text,
            backText: back_text,
            difficulty: difficultyEnum,
            category: category ?? "",
            lastReviewedAt: lastReviewed,
            correctAnswersCount: correct_answers_count ?? 0,
            totalAttemptsCount: total_attempts_count ?? 0
        )
    }
}


// MARK: - FlashcardManager noteId property update

extension FlashcardManager {

    convenience init(noteId: UUID) {
            self.init()
            self.noteId = noteId
            loadFlashcards(noteId: noteId)
        }
}


struct DatabaseFlashcard: Codable {
    let id: UUID
    let front_text: String
    let note_id: UUID?
    let user_id: UUID?
    let back_text: String
    let difficulty: String
    let category: String?
    let last_reviewed_at: String?
    let correct_answers_count: Int?
    let total_attempts_count: Int?

    
}
