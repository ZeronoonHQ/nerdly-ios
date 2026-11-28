//
//  Supabase.swift
//  Nerdly
//
//  Created by Fort on 18/05/2025.
//

import Foundation
import Supabase

/// The one Supabase client (auth session, database in schema "nerdly", storage). Config lives in AppsAPI.swift.
let supabase = SupabaseClient(
    supabaseURL: AppConfig.supabaseURL,
    supabaseKey: AppConfig.supabaseAnonKey,
    options: SupabaseClientOptions(db: .init(schema: AppConfig.databaseSchema))
)

class SupabaseManager: ObservableObject {
    static let shared = SupabaseManager()

    /// Same instance as `supabase`: a second client would keep its own copy of the session and fight over refreshes.
    let client: SupabaseClient = supabase

    private init() {}
}
