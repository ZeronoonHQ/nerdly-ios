//
//  SupabaseService.swift
//  Nerdly
//
//  Created by Fort on 18/05/2025.
//

import Foundation
import Combine
import Supabase

class SupabaseService {
    static let shared = SupabaseService()
    private let supabase = SupabaseManager.shared.client
    
    // MARK: - Notes
    
    func fetchNotes() -> AnyPublisher<[Note], Error> {
        return Future<[Note], Error> { [weak self] promise in
            guard let self = self else {
                promise(.failure(NSError(domain: "SupabaseService", code: 0, userInfo: [NSLocalizedDescriptionKey: "Self is nil"])))
                return
            }
            
            Task {
                do {
                    let response: [DatabaseNote] = try await self.supabase.from("notes")
                        .select()
                        .order("created_at", ascending: false)
                        .execute()
                        .value
                    
                    let notes = response.map { $0.toAppNote() }
                    promise(.success(notes))
                } catch {
                    print("Error fetching notes: \(error)")
                    promise(.failure(error))
                }
            }
        }.eraseToAnyPublisher()
    }
    
    func fetchNote(id: UUID) -> AnyPublisher<Note?, Error> {
        return Future<Note?, Error> { [weak self] promise in
            guard let self = self else {
                promise(.failure(NSError(domain: "SupabaseService", code: 0, userInfo: [NSLocalizedDescriptionKey: "Self is nil"])))
                return
            }
            
            Task {
                do {
                    let response: [DatabaseNote] = try await self.supabase.from("notes")
                        .select()
                        .eq("id", value: id.uuidString)
                        .execute()
                        .value
                    
                    
                    
                    if let databaseNote = response.first {
                        promise(.success(databaseNote.toAppNote()))
                    } else {
                        promise(.success(nil))
                    }
                } catch {
                    print("Error fetching note: \(error)")
                    promise(.failure(error))
                }
            }
        }.eraseToAnyPublisher()
    }
    
    

}

