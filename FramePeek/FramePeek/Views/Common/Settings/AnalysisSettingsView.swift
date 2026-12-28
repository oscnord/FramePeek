import SwiftUI
import FramePeekCore

struct AnalysisSettingsView: View {
    @AppStorage("maxPointsTarget") private var maxPointsTarget: Int = 2000
    @AppStorage("colorAnalysisSampleInterval") private var colorAnalysisSampleInterval: Double = 1.0
    @AppStorage("colorAnalysisMaxSamples") private var colorAnalysisMaxSamples: Int = 1000
    
    // Scope settings
    @AppStorage("waveformScale") private var waveformScale: String = WaveformScale.percentage.rawValue
    @AppStorage("vectorscopeShowReferenceBoxes") private var vectorscopeShowReferenceBoxes: Bool = true
    @AppStorage("generateWaveformData") private var generateWaveformData: Bool = true
    @AppStorage("generateVectorscopeData") private var generateVectorscopeData: Bool = true
    
    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.xxl) {
            SettingsSection(title: "Bitrate Chart") {
                VStack(alignment: .leading, spacing: DesignSystem.Spacing.sm) {
                    HStack {
                        Text("Maximum Points")
                        Spacer()
                        Stepper(value: $maxPointsTarget, in: 500...50_000, step: 500) {
                            Text("\(maxPointsTarget)").monospacedDigit()
                        }
                    }
                    Text("One point per second until the limit is reached.")
                        .font(.system(size: DesignSystem.Typography.footnote))
                        .foregroundStyle(.secondary)
                }
            }

            SettingsSection(title: "Color Analysis") {
                VStack(alignment: .leading, spacing: DesignSystem.Spacing.lg3) {
                    HStack {
                        Text("Sample Interval")
                            .frame(width: 140, alignment: .leading)
                        Spacer()
                        Stepper(value: $colorAnalysisSampleInterval, in: 0.1...10.0, step: 0.1) {
                            Text("\(colorAnalysisSampleInterval, specifier: "%.1f") s")
                                .monospacedDigit()
                                .frame(minWidth: 80, alignment: .trailing)
                        }
                    }

                    Divider()

                    HStack {
                        Text("Maximum Samples")
                            .frame(width: 140, alignment: .leading)
                        Spacer()
                        Stepper(value: $colorAnalysisMaxSamples, in: 100...10_000, step: 100) {
                            Text("\(colorAnalysisMaxSamples)")
                                .monospacedDigit()
                                .frame(minWidth: 80, alignment: .trailing)
                        }
                    }
                    
                    Divider()
                    
                    // Waveform & Vectorscope
                    VStack(alignment: .leading, spacing: DesignSystem.Spacing.lg) {
                        Toggle("Generate Waveform", isOn: $generateWaveformData)
                        
                        if generateWaveformData {
                            Picker("Waveform Scale", selection: $waveformScale) {
                                Text("Percentage (0-100%)").tag(WaveformScale.percentage.rawValue)
                                Text("IRE (0-100+)").tag(WaveformScale.ire.rawValue)
                                Text("Nits (HDR)").tag(WaveformScale.nits.rawValue)
                                Text("Log Nits (HDR)").tag(WaveformScale.logNits.rawValue)
                            }
                            .pickerStyle(.menu)
                        }
                        
                        Divider()
                        
                        Toggle("Generate Vectorscope", isOn: $generateVectorscopeData)
                        
                        if generateVectorscopeData {
                            Toggle("Show Reference Boxes", isOn: $vectorscopeShowReferenceBoxes)
                                .padding(.leading, DesignSystem.Padding.lg)
                        }
                    }
                }
            }
        }
    }
}
