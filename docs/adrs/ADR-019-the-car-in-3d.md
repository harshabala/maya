# ADR-019 The car in 3D

Status: accepted (owner asked for a car to hover over, made in Blender, 2026-12-24)
Builds on: PRD §6.1, §6.6.

## Decision

- **The model is a script.** `design/car/build_car.py` draws the car in Blender and writes `octavia.usdz` and `octavia.json` (sensor positions and cable paths) into the app. Every sensor, controller and cable is its own named part. Rebuild:

  ```
  Blender --background --factory-startup --python design/car/build_car.py -- apps/macos/Sources/Maya/Car/Model/octavia.usdz
  ```

- **It is a drawing, and says so.** The shape follows an Octavia III's general proportions. No position was measured, and what each sensor is comes from Volkswagen's training manuals for this engine and gearbox (`CarSensor.sources`). The page says "typical, not confirmed on your car". Cable routes show what connects to what, not where a loom runs.
- **SceneKit, not RealityKit.** The PRD named RealityKit. The see-through body needs a small shader. SceneKit takes it as text, while RealityKit needs a compiled Metal library, which needs Xcode; Maya builds with the command line tools alone. Apple no longer develops SceneKit, so it is kept to `CarStage.swift` and `CarModel.swift`.
- **Health is this page.** It replaces a list of systems whose values were nearly all dashes. A sensor with no reading says "I can't read this one yet".
- The picture is hidden from VoiceOver. The list under it holds every sensor and opens the same panel.

## Limits

- Wheel speed sensors, the brake controller and exact bus names have no maker's source yet, only general knowledge.
- Scrolling moves the page, so zoom is by pinch or by choosing a sensor.
