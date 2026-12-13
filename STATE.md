# Kren 1.0

Original single-player arcade game for iOS. The Godot 4.4.1 project is self-contained and uses geometry and audio created at runtime. Use landscape orientation. Touch the left disk to steer and adjust pitch. The right pedal controls power, with an upward swipe to trigger an arcade trick. Keyboard controls use the up and down arrows for the two pedals, A/D for direction, W/S for pitch, Space for tricks, C for cameras and Escape for pause. Rotate the bike in the garage by dragging.

The simulation advances in 1/120 s increments. Timed runs last 90 seconds. Vehicle IDs 0, 1, 2 are saved in user://kren.cfg. Personal best trajectories are sampled at 10 Hz. Credits and upgrades are local to the game. There are no in-app purchases or external services.

This branch starts from Veyriloq 0.8.26, commit 76f2ab1e7669539c408012755a6d2ee14406f0e1, IPA SHA-256 a90054f19ef92889ef95517de2333f48db94645e92ba1938e737a8fbb7d71f87. The railway project remains on main. The new bundle has a separate identifier. macOS exports an unsigned iPhone archive for arm64, iOS 16+. Screenshots come from the desktop compatibility renderer.
