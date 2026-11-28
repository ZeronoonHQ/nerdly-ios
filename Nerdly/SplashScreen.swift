//
//  SplashScreen.swift
//  Nerdly
//
//  Created by Fort on 16/05/2025.
//

import SwiftUI

struct SplashScreen: View {
    @State private var isActive = false
    @State private var logoScale: CGFloat = 0.8
    @State private var logoOpacity: Double = 0.5
    
    var body: some View {
        if isActive {
            AuthenticationView()
        } else {
            ZStack {
                LinearGradient(
                    colors: [AppColors.primaryColor, AppColors.secondaryColor],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
                
                VStack(spacing: 20) {
                    Image("logo")
                        .resizable()
                        .cornerRadius(15)
                        .scaledToFit()
                        .frame(width: 120, height: 120)
                        .scaleEffect(logoScale)
                        .opacity(logoOpacity)
                    
                    Text("Nerdly")
                        .font(.custom("SF Pro Display", size: 42).weight(.bold))
                        .foregroundColor(.white)
                        .opacity(logoOpacity)
                    
                    Text("Learn Smarter, Not Harder")
                        .font(.custom("SF Pro Text", size: 18).weight(.medium))
                        .foregroundColor(.white.opacity(0.9))
                        .opacity(logoOpacity)
                }
            }
            .onAppear {
                withAnimation(.easeInOut(duration: 1.2)) {
                    logoScale = 1.0
                    logoOpacity = 1.0
                }
                
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                    withAnimation(.easeInOut(duration: 0.8)) {
                        isActive = true
                    }
                }
            }
        }
    }
}
