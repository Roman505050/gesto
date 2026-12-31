import Testing

@testable import Gesto

struct VolumeStepperTests {
    @Test func oneTurnAtThirtyPercentIsNineteenSteps() {
        var stepper = VolumeStepper(percentPerTurn: 30)
        var total = 0
        for _ in 0..<36 {
            total += stepper.steps(forTurn: 10)
        }

        #expect(total == 19)
    }

    @Test func wholeStepsSurviveSmallTurns() {
        var stepper = VolumeStepper(percentPerTurn: 25)
        var total = 0
        for _ in 0..<36 {
            total += stepper.steps(forTurn: 10)
        }

        #expect(total == 16)
    }

    @Test func carriesFractions() {
        // At 25 percent a turn is 16 steps, so a step is 22.5 degrees.
        var stepper = VolumeStepper(percentPerTurn: 25)

        #expect(stepper.steps(forTurn: 15) == 0)
        #expect(stepper.steps(forTurn: 15) == 1)
        #expect(stepper.steps(forTurn: 15) == 1)
        #expect(stepper.steps(forTurn: 15) == 0)
    }

    @Test func directionChangeDropsTheFraction() {
        var stepper = VolumeStepper(percentPerTurn: 25)

        #expect(stepper.steps(forTurn: 20) == 0)
        #expect(stepper.steps(forTurn: -20) == 0)
        #expect(stepper.steps(forTurn: -3) == -1)
    }

    @Test func negativeTurnsGiveNegativeSteps() {
        var stepper = VolumeStepper(percentPerTurn: 25)

        #expect(stepper.steps(forTurn: -360) == -16)
    }

    @Test func resetDropsTheFraction() {
        var stepper = VolumeStepper(percentPerTurn: 25)

        #expect(stepper.steps(forTurn: 20) == 0)
        stepper.reset()
        #expect(stepper.steps(forTurn: 20) == 0)
    }
}
