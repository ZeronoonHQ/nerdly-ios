//
//  Model.swift
//  Nerdly
//
//  Created by Fort on 22/05/2025.
//

import Foundation
import Supabase
import Combine


struct Profile: Codable, Identifiable {
    
    let id: UUID
    var displayName: String?
    var avatarUrl: String
    
    enum CodingKeys: String, CodingKey {
        case id
        case displayName = "display_name"
        case avatarUrl = "avatar_url"
    }
}


final class ProfileStore: ObservableObject {
@Published var profile: Profile? = nil
@Published var isLoading = false
@Published var error: String? = nil
    
    

static let shared = ProfileStore()
private init() {}

func fetchCurrentUserProfile() async {
    
    isLoading = true
    error = nil

    do {
        let user = try await supabase.auth.session.user

        let profiles: [Profile] = try await supabase
            .from("profiles")
            .select()
            .eq("id", value: user.id)
            .limit(1)
            .execute()
            .value
        
        print(profiles)

        self.profile = profiles.first
    } catch {
        print("Failed to fetch profile:", error)
        self.error = error.localizedDescription
    }

    isLoading = false
}
}

struct AnyEncodable: Encodable {
    private let _encode: (Encoder) throws -> Void

    init<T: Encodable>(_ value: T) {
        self._encode = value.encode
    }

    func encode(to encoder: Encoder) throws {
        try _encode(encoder)
    }
}
