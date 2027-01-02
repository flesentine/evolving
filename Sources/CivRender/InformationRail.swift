import simd

/// Information Age battery shuttle. All local dimensions are metres in the
/// same graded frames as the submitted rails and the two platform decks.
extension ModernRail {
    private static let shell = SIMD3<Float>(0.87, 0.91, 0.93)
    private static let glass = SIMD3<Float>(0.028, 0.065, 0.115)
    private static let lineBlue = SIMD3<Float>(0.02, 0.43, 0.62)
    private static let doorYellow = SIMD3<Float>(1, 0.62, 0.035)

    func platformSign(_ index: Int) -> Float {
        let row = rows[index == 0 ? 9 : rows.count - 10]
        let centre = (stations[index][0] + stations[index][2]) / 2
        return simd_dot(centre - row.point, row.side) < 0 ? 1 : -1
    }

    func stationEquipment() -> [InstanceData] {
        var result = [InstanceData]()
        for i in stations.indices {
            let frame = track.bodyFrame(i == 0 ? 9 : 9 + travel)
            let side = platformSign(i)
            func box(_ x: Float, _ y: Float, _ z: Float, _ w: Float, _ h: Float, _ d: Float, _ c: SIMD3<Float>) {
                let model = frame * translation(SIMD3(side*x,y,z)) * scaleMatrix(SIMD3(w,h,d))
                result.append(InstanceData(model: model, color: SIMD4(c,0)))
            }
            // Paired photovoltaic panels and a continuous line-colour fascia.
            for z in -3...3 {
                for x: Float in [2.59,3.89] {
                    box(x,3.865,Float(z),1.23,0.08,0.94,SIMD3(0.045,0.12,0.24))
                }
            }
            box(1.84,3.62,0,0.065,0.27,7.46,Self.lineBlue)
            // A suspended display, with the supports above head height.
            for z: Float in [-0.58,0.58] { box(2.3,3.27,z,0.05,0.24,0.05,Self.glass) }
            box(2.3,3.01,0,0.12,0.32,1.65,Self.glass)
            box(2.235,3.03,-0.24,0.018,0.08,0.9,Self.doorYellow)
            box(2.235,3.03,0.53,0.018,0.08,0.31,Self.shell)
            // The kiosk backs onto the canopy column, between the two seats.
            box(3.85,1.61,0,0.56,1.6,0.52,Self.lineBlue)
            box(3.56,2,0,0.04,0.43,0.41,Self.glass)
            box(3.535,2.02,0,0.018,0.23,0.32,Self.shell)
            box(3.55,1.57,0,0.08,0.075,0.22,Self.doorYellow)
        }
        return result
    }

    /// Half a second to slide, two seconds fully open, then close before motion.
    func doorTravel(_ time: Float) -> (side: Float, fraction: Float) {
        let t = time - floor(time / period) * period
        let first = min(t, period - t)
        let last = abs(t - period / 2)
        let amount = min(1,max(0,(1.5 - min(first,last)) * 2))
        return (platformSign(first < last ? 0 : 1), amount * amount * (3 - 2 * amount))
    }

    func shuttle(_ frame: simd_float4x4, time: Float) -> [InstanceData] {
        var parts = [InstanceData]()
        let door = doorTravel(time)
        func box(_ x: Float, _ y: Float, _ z: Float, _ w: Float, _ h: Float, _ d: Float, _ c: SIMD3<Float>) {
            let model = frame * translation(SIMD3(x,y,z)) * scaleMatrix(SIMD3(w,h,d))
            parts.append(InstanceData(model: model, color: SIMD4(c,0)))
        }
        box(0,0.68,0,2.55,0.28,12,Self.glass)
        box(0,3.12,0,2.58,0.22,12,Self.shell)
        box(0,3.31,0,2.20,0.16,11.85,Self.shell)
        for end: Float in [-1,1] {
            box(0,3.50,2.1*end,1.55,0.22,2.55,Self.glass)
            for i in -3...3 {
                box(0,3.63,2.1*end + Float(i)*0.29,1.35,0.04,0.11,SIMD3(0.32,0.4,0.45))
            }
            box(0,1.33,5.86*end,2.51,1.02,0.32,Self.lineBlue)
            box(0,2.43,5.86*end,2.48,1.18,0.26,Self.glass)
            box(0,2.84,6*end,1.12,0.075,0.05,Self.doorYellow)
            for x: Float in [-0.88,0.88] {
                box(x,1.53,6.035*end,0.44,0.14,0.06,Self.shell)
            }
        }
        // Leave real openings beside the platform. Two sliding leaves meet
        // in the centre of each 1.2 m vestibule when the train is in motion.
        for side: Float in [-1,1] {
            for (z, length): (Float, Float) in [(0,6.8),(-5.18,1.16),(5.18,1.16)] {
                box(1.22*side,1.34,z,0.12,1.04,length,Self.shell)
                box(1.22*side,2.435,z,0.12,1.15,length,Self.glass)
                box(1.29*side,1.04,z,0.025,0.26,length,Self.lineBlue)
            }
            for i in -2...2 {
                box(1.292*side,2.44,Float(i)*1.14,0.032,1.14,0.07,Self.shell)
            }
            let slide: Float = door.side == side ? door.fraction * 0.59 : 0
            for end: Float in [-1,1] {
                for sign: Float in [-1,1] {
                    let z = end * 4 + sign * (0.3 + slide)
                    box(side*1.33,1.915,z,0.085,2.19,0.6,Self.doorYellow)
                    box(side*1.38,2.33,z,0.025,0.91,0.42,Self.glass)
                }
            }
        }
        return parts
    }
}
