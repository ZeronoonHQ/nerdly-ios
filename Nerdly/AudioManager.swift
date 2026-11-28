//
//  AudioManager.swift
//  Nerdly
//
//  Created by Fort on 18/05/2025.
//

import Foundation
import Combine
import AVFoundation

class AudioManager: ObservableObject {
    @Published var isPlaying = false
    @Published var currentTime: TimeInterval = 0
    @Published var duration: TimeInterval = 0
    @Published var isLoading = false
    @Published var errorMessage: String?
    
    private var player: AVPlayer?
    private var timeObserver: Any?
    private var cancellables = Set<AnyCancellable>()
    

    func setupAudio(url: String) {
        guard let audioURL = URL(string: url) else {
            errorMessage = "Invalid audio URL"
            return
        }
        
        
        
        isLoading = true
        
        player = AVPlayer(url: audioURL)
        
        // Setup time observer
        let interval = CMTime(seconds: 0.1, preferredTimescale: CMTimeScale(NSEC_PER_SEC))
        timeObserver = player?.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] _ in
            self?.updateCurrentTime()
        }
        
        // Observe player status
        player?.publisher(for: \.status)
            .sink { [weak self] status in
                DispatchQueue.main.async {
                    self?.isLoading = false
                    if status == .failed {
                        self?.errorMessage = "Failed to load audio"
                    }
                }
            }
            .store(in: &cancellables)
        
        // Observe duration
        player?.currentItem?.publisher(for: \.duration)
            .compactMap { $0.seconds }
            .sink { [weak self] duration in
                DispatchQueue.main.async {
                    self?.duration = duration
                }
            }
            .store(in: &cancellables)
        
        // Observe playback end
        NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    self?.isPlaying = false
                    self?.seek(to: 0)
                }
            }
            .store(in: &cancellables)
    }
    
    func togglePlayback() {
        guard let player = player else { return }
        
        if isPlaying {
            player.pause()
        } else {
            player.play()
        }
        
        isPlaying.toggle()
    }
    
    func seek(to time: TimeInterval) {
        let cmTime = CMTime(seconds: time, preferredTimescale: CMTimeScale(NSEC_PER_SEC))
        player?.seek(to: cmTime)
    }
    
    private func updateCurrentTime() {
        guard let player = player else { return }
        currentTime = player.currentTime().seconds
    }
    
    deinit {
        if let timeObserver = timeObserver {
            player?.removeTimeObserver(timeObserver)
        }
    }
}
