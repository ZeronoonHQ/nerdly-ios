import Supabase
import SwiftUI
import Combine
import GoogleSignIn
import GoogleSignInSwift
import AuthenticationServices

class AuthManager: ObservableObject {
    @Published var isAuthenticated: Bool = false
    @Published var isShowingSplash: Bool = true
    @Published var shouldShowWelcome: Bool = false
    @AppStorage("hasCompletedOnboarding") var hasCompletedOnboarding = false
    @AppStorage("hasSeenWelcome") var hasSeenWelcome = false
    @Published var isNewUser: Bool = true
    @Published var isGuest: Bool = false
    @Published var isLoading: Bool = false
    
    init() {
        // Start with splash screen
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            self.isShowingSplash = false
        }
        
        Task {
            await updateAuthStatus()
            if !isAuthenticated {
                await restoreGuestSession()
            }
        }
    }
    
    func completeOnboarding() {
        hasCompletedOnboarding = true
    }
    
    func discompleteOnboarding() {
        hasCompletedOnboarding = false
    }
    
    func completeWelcome() {
        hasSeenWelcome = true
        shouldShowWelcome = false
        hasCompletedOnboarding = true
    }
    
    func signInWithGoogle() async {
        guard let rootViewController = UIApplication.shared.windows.first?.rootViewController else {
            print("❌ No root view controller found")
            return
        }

        do {
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: rootViewController)
            
            guard let idToken = result.user.idToken?.tokenString else {
                print("❌ No idToken found")
                return
            }
            
            let accessToken = result.user.accessToken.tokenString
            
            // Authenticate with Supabase
            try await supabase.auth.signInWithIdToken(
                credentials: OpenIDConnectCredentials(
                    provider: .google,
                    idToken: idToken,
                    accessToken: accessToken
                )
            )
            
            await updateAuthStatus()
            
            await MainActor.run {
                if let userId = supabase.auth.currentUser?.id.uuidString {
                    UserDefaults.standard.set(userId, forKey: userId)
                    
                    // Show welcome screen for new users
                    if isNewUser && !hasSeenWelcome {
                        shouldShowWelcome = true
                    } else {
                        completeOnboarding()
                    }
                }
            }
        } catch {
            print("❌ Google Sign-In failed: \(error.localizedDescription)")
        }
    }
    
    func signInWithApple(_ result: Result<ASAuthorization, Error>) async {
        isLoading = true
        do {
            guard let credential = try result.get().credential as? ASAuthorizationAppleIDCredential else {
                print("❌ No Apple ID Credential")
                isLoading = false
                return
            }

            guard let idToken = credential.identityToken.flatMap({ String(data: $0, encoding: .utf8) }) else {
                print("❌ Invalid ID Token")
                isLoading = false
                return
            }

            let session = try await supabase.auth.signInWithIdToken(
                credentials: .init(provider: .apple, idToken: idToken)
            )
            
            await updateAuthStatus()
            
            await MainActor.run {
                if let userId = supabase.auth.currentUser?.id.uuidString {
                    UserDefaults.standard.set(userId, forKey: userId)
                    
                    // Show welcome screen for new users
                    if isNewUser && !hasSeenWelcome {
                        shouldShowWelcome = true
                    } else {
                        completeOnboarding()
                    }
                }
            }

            print("✅ Signed in successfully: \(session)")

        } catch {
            print("❌ Sign in error: \(error.localizedDescription)")
        }
        isLoading = false
    }
    
    func updateAuthStatus() async {
        do {
            let session = try await supabase.auth.session
            await MainActor.run {
                isAuthenticated = true
                isGuest = session.user.isAnonymous
            }
            // a missing profile row means a new user (and every Nerdly table needs one, so create it now)
            let existed = await ensureProfile(for: session.user)
            await MainActor.run {
                isNewUser = !existed
            }
            await logInPurchases(session.user.id)
        } catch {
            await MainActor.run {
                isAuthenticated = false
            }
        }
    }
    
    /// Makes sure the user has a row in nerdly.profiles (notes, folders, quizzes... all reference it).
    /// Returns whether it already existed.
    @discardableResult
    func ensureProfile(for user: User) async -> Bool {
        struct ProfileRow: Codable { let id: UUID }
        struct NewProfile: Encodable { let id: UUID; let display_name: String? }
        do {
            let rows: [ProfileRow] = try await supabase.from("profiles").select("id").eq("id", value: user.id).execute().value
            if !rows.isEmpty { return true }
            let name = user.email.flatMap { $0.split(separator: "@").first.map(String.init) }
            try await supabase.from("profiles").insert(NewProfile(id: user.id, display_name: name)).execute()
        } catch {
            print("❌ Profile check/create failed: \(error)")
        }
        return false
    }
    
    func checkAuthStatus(completion: @escaping (Bool) -> Void) {
        Task {
            do {
                let session = try await supabase.auth.session
                await MainActor.run {
                    isAuthenticated = (session.user != nil)
                    completion(isAuthenticated && hasCompletedOnboarding)
                }
            } catch {
                await MainActor.run {
                    isAuthenticated = false
                    completion(false)
                }
            }
        }
    }
    
    /// Called when no stored session was found. A guest whose session is gone can't be resumed (their data belonged
    /// to that anonymous user), so a remembered guest starts a fresh guest session instead of an unauthenticated one.
    func restoreGuestSession() async {
        guard !isAuthenticated else { return }
        if UserDefaults.standard.string(forKey: "guestUserID") != nil {
            print("ℹ️ Guest session expired; starting a new guest session")
            await signInAsGuest()
        }
    }
    
    func startGuestSession() async {
        if isAuthenticated { return }
        await signInAsGuest()
    }

    func signInAsGuest() async {
        do {
            let session = try await supabase.auth.signInAnonymously()
            let guestID = session.user.id.uuidString
            print("✅ Guest signed in: \(guestID)")
            await ensureProfile(for: session.user)
            await logInPurchases(session.user.id)

            UserDefaults.standard.set(guestID, forKey: "guestUserID")
            
            await MainActor.run {
                isGuest = true
                isAuthenticated = true
                
                // Show welcome screen for guest users too
                if !hasSeenWelcome {
                    shouldShowWelcome = true
                } else {
                    completeOnboarding()
                }
            }
        } catch {
            print("❌ Error signing in as guest: \(error)")
        }
    }

    func signOut() async {
        do {
            try await supabase.auth.signOut()
        } catch {
            // still sign out locally (e.g. the account was just deleted on the server)
            print("❌ Sign out error: \(error.localizedDescription)")
        }
        await MainActor.run {
            isAuthenticated = false
            isNewUser = false
            isGuest = false
            hasCompletedOnboarding = false
            shouldShowWelcome = false
        }
        
        // Remove guest session properly
        if UserDefaults.standard.string(forKey: "guestUserID") != nil {
            UserDefaults.standard.removeObject(forKey: "guestUserID")
            print("✅ Guest session cleared")
        }
        await logOutPurchases()
    }
    
    // Email/Password login
    func signInWithEmail(email: String, password: String) async throws {
        isLoading = true
        
        do {
            let authResult = try await supabase.auth.signIn(email: email, password: password)
            print("Login successful! User ID: \(authResult.user.id)")
            
            await updateAuthStatus()
            
            await MainActor.run {
                if let userId = supabase.auth.currentUser?.id.uuidString {
                    UserDefaults.standard.set(userId, forKey: userId)
                }
                
                // Existing users skip welcome
                completeOnboarding()
                isLoading = false
            }
            
        } catch {
            await MainActor.run {
                isLoading = false
            }
            throw error
        }
    }
    
    // Email/Password registration
    func signUpWithEmail(email: String, password: String) async throws {
        isLoading = true
        
        do {
            let authResult = try await supabase.auth.signUp(email: email, password: password)
            print("Sign up successful! User ID: \(authResult.user.id)")
            
            await updateAuthStatus()
            
            await MainActor.run {
                if let userId = supabase.auth.currentUser?.id.uuidString {
                    UserDefaults.standard.set(userId, forKey: userId)
                }
                
                // New users see welcome screen
                if !hasSeenWelcome {
                    shouldShowWelcome = true
                } else {
                    completeOnboarding()
                }
                
                isLoading = false
            }
            
        } catch {
            await MainActor.run {
                isLoading = false
            }
            throw error
        }
    }
}
