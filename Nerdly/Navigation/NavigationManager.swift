//
//  NavigationManager.swift
//  Nerdly
//
//  Created by Fort on 16/05/2025.
//

import Foundation
import SwiftUI

class AppNavigationManager: ObservableObject {
    @Published var path = NavigationPath()
    @Published var selectedTab: Int = 0
    
    ////
    
    func goToTab(_ index: Int) { selectedTab = index }

        func push(_ route: AppRoute) {
            path.append(route)
        }

        func goBack() {
            if !path.isEmpty {
                path.removeLast()
            }
        }

        func popToRoot() {
            path.removeLast(path.count)
        }

        func smartNavigate(to route: AppRoute) {
            switch route {
            case .settingsPage, .editProfile:
                selectedTab = 3
                push(route)
            default:
                push(route)
            }
        }
    
    
    ///
    
    
    func reset() {
        path = NavigationPath()
    }
    
//    func navigate(to route: String) {
//        path.append(route)
//    }
    
    func navigate(to route: AppRoute) {
        print(route)
        path.append(route)
    }
}



enum AppRoute: Hashable {
    case home
    case login
    case settingsPage
    case editProfile
    

    // Add identifiers or parameters if needed in the future
}




struct CircularProgressViewStyle: ProgressViewStyle {
func makeBody(configuration: Configuration) -> some View {
ZStack {
Circle()
.stroke(Color.gray.opacity(0.2), lineWidth: 6)
.frame(width: 40, height: 40)

        Circle()
            .trim(from: 0.0, to: 0.7)
            .stroke(
                AngularGradient(gradient: Gradient(colors: [.green, .white]), center: .center),
                style: StrokeStyle(lineWidth: 6, lineCap: .round)
            )
            .rotationEffect(.degrees(configuration.fractionCompleted ?? 0))
            .frame(width: 40, height: 40)
            .rotationEffect(.degrees(360))
            .animation(.linear(duration: 1).repeatForever(autoreverses: false), value: UUID())
    }
}
}

