Urban Air Superiority — Windows 64-bit

1. Extract the entire downloaded ZIP. Do not run the EXE from inside the ZIP.
2. Double-click SkylineRally.exe (or UrbanAirSuperiority). No Godot editor is needed.
3. Choose Enter Combat → Select Combat Zone → Select Airframe (Trainer, Brawler, Stealth Bomber, or Interceptor) → Host or Join.
4. To host friends, connect Tailscale before launching the game. Host Bind IP auto-fills with THIS PC's Tailscale IPv4. Set Game Mode (Urban FFA, Urban TDM, or Gate Race) and bot fill count, UDP port (default 7123), then click Host & Fly. For solo play, change Host Bind IP to 127.0.0.1; without Tailscale it already defaults there.
5. To join, enter the HOST's Tailscale IPv4 and the same UDP port, then Join Combat. Both players must be on the same authorized tailnet; the host's match settings are shared with joiners. If Tailscale starts after the game, restart it or edit Host Bind IP.
6. Flight Controls: W/S pitch; A/D bank/roll; Q/E yaw; Shift boost; Ctrl airbrake.
   Combat Controls: Left Click / Space fires active weapon; F / Tab / Mouse Wheel / 1,2,3 cycles weapon between Guns (Light MG), Cannons (Rotary), and Missiles (Heat Seekers / Rockets / Bombs); Right Click secondary weapon shortcut; X countermeasures / flares. V toggles 1st/3rd-person view; Hold Left Alt + Mouse looks around.

The build is unsigned. Windows may warn that its publisher is unknown; only proceed if you trust the sender. The public website hosts this ZIP, not a public multiplayer server. The GUI was tested with two clients on the same PC over loopback and its own Tailscale IPv4; joining from a second device has not yet been verified.
