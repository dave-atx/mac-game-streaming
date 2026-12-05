-- A Mac app for playing ME LE on the Mac itself, without a stream. install.sh compiles it into a stay-open applet
-- and fills in GS_HOME.
--   Open: runs me-launch.sh (same path as a stream, minus Sunshine; set-display.sh picks the main display).
--   Quit (Cmd-Q on this app, or Quit from its Dock menu): runs me-quit.sh, which closes the game and lets the EA
--     app finish its cloud-save upload before stopping the bottle.
--   Quitting from inside the game: once the game's processes are gone, this runs me-quit.sh and quits itself.
property gsHome : "@GS_HOME@"
property phase : "starting" -- starting, playing, done
property startedAt : missing value

on sh(cmd)
	-- A login-free, minimal environment: the scripts set PATH and everything else themselves.
	return do shell script "export GS_HOME=" & quoted form of gsHome & "; " & cmd
end sh

on gameRunning()
	-- The same check me-launch.sh uses: EA's Steam launcher, the ME LE launcher or a game.
	try
		sh(". \"$GS_HOME/scripts/wine-env.sh\"; wine winedbg --command 'info proc' 2>/dev/null | grep -qE 'EASteamLauncher|MassEffect'")
		return true
	on error
		return false
	end try
end gameRunning

on stopGame()
	try
		sh("pkill -f 'examples/mass-effect-le/me-launch.sh' ; \"$GS_HOME/examples/mass-effect-le/me-quit.sh\"")
	end try
end stopGame

on run
	set phase to "starting"
	set startedAt to current date
	sh("nohup \"$GS_HOME/examples/mass-effect-le/me-launch.sh\" >/dev/null 2>&1 &")
end run

on idle
	if phase is "starting" then
		if gameRunning() then
			set phase to "playing"
		else if (current date) - startedAt > 300 then
			-- me-launch.sh gives up after about 3 minutes.
			display alert "Mass Effect didn't start" message "Run gs logs in Terminal to see why." as warning
			set phase to "done"
			stopGame()
			quit
		end if
	else if phase is "playing" then
		if not gameRunning() then
			set phase to "done"
			stopGame()
			quit
		end if
	end if
	return 10
end idle

on quit
	if phase is not "done" then
		set phase to "done"
		stopGame()
	end if
	continue quit
end quit
