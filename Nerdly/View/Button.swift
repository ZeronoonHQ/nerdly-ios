//
//  Button.swift
//  Nerdly
//
//  Created by Fort on 10/05/2025.
//

import SwiftUI

struct CustomButton: View {
    var body: some View {
        
        
        Button(action: {
            // Action goes here
        }) {
            HStack {
                Image(systemName: "plus")
                    .foregroundStyle(.white)
                Text("Create New")
                    .foregroundStyle(.white)
            }
        }
        .frame(maxWidth: 150, maxHeight: 50)
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: 15))


            
        

    }
}

#Preview {
    CustomButton()
}
