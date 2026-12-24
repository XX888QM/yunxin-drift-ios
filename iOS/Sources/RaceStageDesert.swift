import RealityKit
import UIKit
import simd

extension RaceAtmosphere {
    static var desert: RaceAtmosphere {
        var value = RaceAtmosphere(environment: "desert_canyon", sky: UIColor(red: 0.62, green: 0.72, blue: 0.82, alpha: 1),
                                   sunIntensity: 4_700, sunColor: UIColor(red: 1, green: 0.83, blue: 0.62, alpha: 1))
        value.sunDirection = [-0.75, 0.42, 0.50]
        value.lightingExponent = -0.25
        value.showsSkybox = false
        value.fog.color = [0.56, 0.50, 0.50]
        value.fog.sunColor = [1.25, 0.86, 0.54]
        value.fog.density = 0.0012
        value.fog.start = 40
        value.fog.heightFalloff = 0.012
        value.fog.sunSharpness = 7
        value.fog.sky = 0.35
        value.look.exposure = 1.04
        value.look.contrast = 1.12
        value.look.saturation = 1.06
        value.look.shadowTint = [0.94, 0.98, 1.10]
        value.look.highlightTint = [1.04, 1.0, 0.93]
        value.look.bloomThreshold = 0.92
        value.look.bloomStrength = 0.38
        value.look.fringe = 0.18
        return value
    }
}

extension RaceStage {
    func makeDesert(_ track: RaceTrack, ground: RaceTerrain) throws {
        weatherRails()
        dressPaddock()
        fuelStop(at: 742, lateral: 27)
        motel(at: 806, lateral: 30)
        motelSign(at: 776, side: 1, offset: 22)
        oldHighway([(694, 15.4), (720, 15.4), (770, 15.4), (826, 15.4), (838, 17), (847, 23), (852, 34), (853, 58)], width: 6.4)
        trestle(at: 1_392)
        windPump(at: 1_040, lateral: 25)
        telegraph(from: 660, to: 884, side: 1, offset: 11.2, seed: 1)
        telegraph(from: 968, to: 1_124, side: 1, offset: 15.5, spacing: 52, seed: 2)
        telegraph(from: 1_532, to: 1_640, side: 1, offset: 14.5, spacing: 52, seed: 3)
        telegraph(from: 1_764, to: 1_876, side: 1, offset: 14, spacing: 56, seed: 4)
        telegraph(from: 1_968, to: 2_070, side: 1, offset: 15, seed: 5)
        ranchFence(from: 960, to: 1_126, side: 1, offset: 12.6, seed: 6)
        ranchFence(from: 1_490, to: 1_632, side: -1, offset: 13, seed: 7)
        ranchFence(from: 1_752, to: 1_898, side: 1, offset: 12.2, seed: 8)
        for (along, side, offset, design) in [(296.0, 1.0, 19.0, RacePrint.boardOrange), (1_010, 1.0, 21, .boardDark), (1_520, 1.0, 22, .boardOrange), (1_872, 1.0, 21, .boardDark)] {
            let spot = lane.frame(at: along).plan(side * offset)
            billboard(design, at: spot, yaw: facing(from: spot, toward: lane.frame(at: along - 70).position), width: 9, height: 4.5, legs: 3.6)
        }
        boards(from: 880, to: 946, side: 1, offset: Self.railOffset + 0.10, base: 0.14, height: 0.30, designs: [.stripArrows])
        boards(from: 1_898, to: 1_962, side: 1, offset: Self.railOffset + 0.10, base: 0.14, height: 0.30, designs: [.stripArrows])
        stirDesert()
        surfaceDesert()
    }
}
