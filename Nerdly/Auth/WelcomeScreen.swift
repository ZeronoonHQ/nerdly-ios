//
//  WelcomeScreen.swift
//  Nerdly
//
//  Created by Fort on 23/05/2025.
//

import Foundation
import SwiftUI

struct WelcomeScreen: View {
    @State private var currentPage = 0
    @EnvironmentObject var authManager: AuthManager
    
    let features = [
        OnboardingFeature(
            icon: "brain.head.profile",
            title: "Learn with Feynman Technique",
            description: "Master complex concepts by explaining them simply. Our AI helps you break down difficult topics into easy-to-understand notes."
        ),
        OnboardingFeature(
            icon: "waveform.circle",
            title: "Convert Audio to Notes",
            description: "Transform lectures, podcasts, and recordings into structured, searchable notes automatically."
        ),
        OnboardingFeature(
            icon: "doc.text.magnifyingglass",
            title: "Smart Document Processing",
            description: "Upload PDFs, textbooks, and documents. Get AI-generated summaries and key insights instantly."
        )
    ]
    
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [AppColors.thirdColor, AppColors.lightGray],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Skip button
                HStack {
                    Spacer()
                    Button("Skip") {
                        authManager.completeWelcome()
                    }
                    .font(.custom("SF Pro Text", size: 16))
                    .foregroundColor(AppColors.primaryColor)
                    .padding(.trailing, 20)
                    .padding(.top, 10)
                }
                
                Spacer()
                
                // Content
                TabView(selection: $currentPage) {
                    ForEach(0..<features.count, id: \.self) { index in
                        OnboardingPage(feature: features[index])
                            .tag(index)
                    }
                }
                .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
                .frame(maxHeight: 400)
                
                // Page indicator
                HStack(spacing: 8) {
                    ForEach(0..<features.count, id: \.self) { index in
                        Circle()
                            .fill(currentPage == index ? AppColors.primaryColor : AppColors.textColor.opacity(0.3))
                            .frame(width: 8, height: 8)
                            .animation(.easeInOut, value: currentPage)
                    }
                }
                .padding(.vertical, 30)
                
                // Action button
                Button(action: {
                    if currentPage < features.count - 1 {
                        withAnimation {
                            currentPage += 1
                        }
                    } else {
                        authManager.completeWelcome()
                    }
                }) {
                    Text(currentPage < features.count - 1 ? "Next" : "Get Started")
                        .font(.custom("SF Pro Text", size: 16).weight(.semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(
                            LinearGradient(
                                colors: [AppColors.primaryColor, AppColors.primaryColor.opacity(0.8)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .cornerRadius(12)
                }
                .padding(.horizontal, 40)
                .padding(.bottom, 40)
            }
        }
        .navigationBarHidden(true)
    }
}

struct OnboardingFeature {
    let icon: String
    let title: String
    let description: String
}

struct OnboardingPage: View {
    let feature: OnboardingFeature
    
    var body: some View {
        VStack(spacing: 30) {
            Image(systemName: feature.icon)
                .font(.system(size: 80))
                .foregroundColor(AppColors.primaryColor)
            
            VStack(spacing: 16) {
                Text(feature.title)
                    .font(.custom("SF Pro Display", size: 24).weight(.bold))
                    .foregroundColor(AppColors.textColor)
                    .multilineTextAlignment(.center)
                
                Text(feature.description)
                    .font(.custom("SF Pro Text", size: 16))
                    .foregroundColor(AppColors.textColor.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .lineLimit(nil)
                    .padding(.horizontal, 40)
            }
        }
    }
}
