# Veyriloq 0.5
Godot 4.4.1 release, iOS 16+, arm64, com.sallo22.veyriloq. The build number is the GitHub Actions run. IPA has no development or distribution signature.

The route uses local negative Z for outbound travel. At an endpoint the train rotates by π and the camera and boarding side follow the new direction. Train IDs 0–5 are stable save keys. ID 2 has the fictional magnetic deck. Cars use centers −22.4, 0, 22.4 m. Passenger coordinates are local to the train. Station coordinates are local to each terminal. The dynamic set includes 38 people at a station, 28 passengers in three cars and one driver.

The renderer test launches the same main scene as the export. Gameplay can also be exercised headless. No external models or network services required. iOS speech uses installed Russian voices when available.

Hand-input, station transfer, direction change and return checks passed on Godot 4.7.2 headless. Gameplay preview uses Godot 4.4.1 on Linux. Signing and a hardware iPhone run are still required. Version 0.5 build 20 SHA-256 was 6475cb4ccce6454129c4ba4923e08622d99d760a3c2b4be2f1376fb3fe42c717 before the pedestrian separation and subtitle adjustments.

## 0.6
Trip statistics live in handset.gd. A single tap opens the live trip view in all camera modes. Its Menu button opens the original apps. Fare prices are still shown when buying tickets. A separate control returns to the cabin. Checking the phone on the magnetic deck temporarily stabilizes the player. Cab labels display route names only. First launch selects train 4 and existing saves retain their selected train.
New shaders cover the custom lofted cab, urban facades, metal, deck, wood and reflective terminal floor.
Phone and HUD regression checks run before image capture. Live trip distance integrates actual movement, including the last tick of a stop, in both directions. The in-game trip preview advances through the same simulation to the displayed speed. Character shading, blinking, clothing and deck gloves were further detailed.

Touch tests use Input.parse_input_event and flush_buffered_events so that Godot receives screen touches through its input system. Page transitions hide prior children and queue them for deletion after dispatch. Verified on Godot 4.4.1 (49a5bc7b6) and 4.7.2. The six-run distance test measured 4320 m across three stations and both directions, with the displayed speed at zero after each arrival.
