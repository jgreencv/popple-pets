# Z World character and clothing handoff

Zeke is the authored protagonist of the tutorial and introduction. The intended player flow unlocks creation of the player's own character afterward. Twin swords are the first class. Greatsword belongs to level 60 succession. These are progression decisions; the review scenes demonstrate appearance and motion. The tutorial unlock, class gates and progression still require gameplay implementation.

## Review order

1. **Approve the body.** Review the front, side and three-quarter silhouette in neutral and raised-arm poses. Inspect the pelvis where the briefs divide into two leg openings. Run, turn, jump and roll with the same body definition.
2. **Fit the clothing.** Sample the same torso dimensions for the navy knit. Tuck the lower edge into the fitted waistband. Pin the tucked edge, belt band and buckle to the pelvis. Inspect the buckle and both hips under twist, deep flexion and lateral weight transfer across Lean, Zeke and Broad. The current builder replaces covered skin with garment geometry. Some accessories still use authored offsets and need individual fitting.
3. **Move the dressed body through space.** Read foot plants against fixed floor marks. Check front-facing left and right travel, reversals, jump landing and roll recovery. Preserve the silhouette through a change of direction.
4. **Activate the rings, then move armed.** The left middle-finger signet and right ring-finger band each supply a blade. Watch the particles leave each ring, assemble at the corresponding grip, and settle. Keep both blades visible during guarded side steps and the first cut. Test input, collisions and target reaction in gameplay before approving combat feel.
5. **Verify the creator.** On the Outfit tab, alternate Base and Enzo navy and preview idle, run and both side steps. Repeat after changing waist, chest and muscle. Keep canonical tutorial Zeke distinct from the player's later choices.

## What the Godot branch implements

ZekeBuild creates a single skeleton and skinned mesh from body and garment sections. Height scales the actor globally. Width, depth, head and hand settings have local effects. Shared torso measurements fit the polo; explicit attachment points keep the belt and finger rings aligned. New garments need their own fit and coverage rules.

ZekeRig supplies the original movement and twin-blade clips. The armed review moves the actor across the floor using the planted foot. The standalone creator prototype and the canonical Zeke review use the same builder. The beach gameplay actor still uses its earlier rig; integration of creator definitions into the playable controller remains open.

## Reproduce the review

From the repository root with Godot 4.7, run:

```sh
godot z/tools/zeke_locomotion.tscn -- --armed --build=Zeke
godot z/tools/zeke_locomotion.tscn -- --build=Broad
godot z/tools/zeke_create.tscn
```

The first scene shows the waist, ring activation, armed strafing and a single cut. The second shows run, jump and roll. The third is the standalone creator preview.

## Reference roles

Use KurtzPel for evaluating changes to the body during creation. Use Kingdom Hearts and Final Fantasy Tactics as direction for silhouette, costume readability and color in original Z World art. Use the Black Desert Warrior recording for weight transfer, acceleration and recovery. The world bible anchors Zeke's identity, navy outfit, jewelry and nanites. [Z World bible](https://claude.ai/artifact/7VwoUoAYyWX9eJkj1i7RXS)

## Human movement reference pass

The unarmed comparison scene runs with `--step-study`. Review one side step at normal speed and then frame by frame. Mark when the supporting knee bends, the other shoe clears the floor, the pelvis crosses toward the new support, and the trailing shoe settles. The procedural motion is a working hypothesis until checked against a performer.

For a first reference take, use a stationary camera around hip height. Keep the head, shoes and floor visible, with enough room to move laterally. Record a neutral front and side stance, then a relaxed side step, plant, reverse and settle. Repeat at gameplay pace. A simultaneous three-quarter view from a second camera helps resolve rotation; a clap synchronizes the two views. Record in good light at 60 fps if available. A single phone is sufficient for visual timing and silhouettes. Use a measured floor mark for travel and preserve the original recording speed.

Compare shoulder-to-hip length, hip-to-knee length, knee-to-floor length and joint centers in neutral and loaded poses. Use the performer's timing and contact order to guide Zeke's original stylized proportions. Fit the trousers and polo to those poses before approving weapon animation. Look for cloth compression over the bent hip, a stable buckle, loops that wrap the leather, and a settle as the body recovers. Judge empty-hand motion first, then blade movement with glow off, then the ring effect at gameplay distance.

### Canon take 010A4628

The front-facing excerpt at 1:14.5–1:17.0 is the dressed movement study. Waistband and ankle positions were marked by eye at six samples per second and interpolated in Godot. Depth, joint rotations and scene scale are authored estimates. Play `godot z/tools/zeke_locomotion.tscn -- --capture-study` or choose **Reference Step** in the creator's Outfit tab. Review the opening stance, trailing-foot gather and reversal in real time. The trouser knee uses extra shaping rings that bend with the leg. The take shows trousers and exposed torso; tucked-polo drag still needs a clothed reference.

For combat after clothing approval, index **0:48–0:50.5** for the alternating silhouette of the shoulders and arms and the return to guard. The free hand stays close to the body while the other travels. Compare that timing to the target movement and recovery in the Black Desert Warrior recording around **0:07.5–0:09**. Use those observations to pose Zeke's original twin-sword animation, then layer the ring formation and glow. The Canon clip contains empty-hand movement; blade weight and grip still need separate artistic judgment.

### Dressed step and blade review

The reference step now includes independent hand heights, head displacement relative to the waistband, and near-ankle hem lifts. Hem motion supplies a timing cue where the camera crops the heel. Each preset uses the same timing. In Enzo navy, the shade and light lip behind each knee respond to that leg's flexion. They fade at extension. This is a localized shading correction; the garment still uses its skinned mesh for silhouette and fit.

Capture each build with `--capture-study --build=Lean`, `--build=Zeke` or `--build=Broad`. Add `--rear-fit` for the close view behind the knees. Then run `--armed --matte` and `--armed` from the same review scene to compare the actual blade path with the nanite treatment. Review both wrist sockets and the visible blade edge during the draw, strafe and first cut. The twin-blade setup uses smaller particles to keep the blade edge readable.

### Playable waterfront review

Open `res://z/tools/zeke_playable.tscn` to steer the creator rig on a bounded Seabright promenade. WASD or arrows move, right-drag orbits, E draws or returns the twin swords, J or left-click strikes, Space jumps and Shift rolls. On a standard gamepad, use the left stick to move, right stick to orbit, Y to draw, X to strike, A to jump and B to roll.

With blades returned, pressing attack buffers the first strike through ring formation. Press attack during recovery to queue one follow-up. Hold movement through the end of the cut to judge when steering returns. This local review covers movement, visual recovery and world collisions; enemy contact and damage are separate gameplay work.
