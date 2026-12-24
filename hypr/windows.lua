local function add_pip_rule(name, match, size, move)
	hl.window_rule({
		name = name,
		match = match,
		float = true,
		pin = true,
		size = size,
		keep_aspect_ratio = true,
		border_size = 0,
		no_shadow = true,
		no_blur = true,
		move = move,
	})
end

hl.window_rule({
	name = "hide-screen-share-indicator",
	match = { title = ".*is sharing.*" },
	workspace = "special silent",
})

add_pip_rule("pip-video", { title = "(Picture.?in.?[Pp]icture)" }, { 480, 270 }, {
	"(monitor_w-window_w-5)",
	"39", -- 34px bar + 5px gaps_out
})

add_pip_rule("pip-meet", { title = "^Meet - [a-zA-Z0-9]{3}-[a-zA-Z0-9]{4}-[a-zA-Z0-9]{3}$" }, { 600, 338 }, {
	"(monitor_w-window_w-5)",
	"(monitor_h-window_h-5)",
})

add_pip_rule("pip-zoom", { title = "^(.+'s )?Zoom Meeting$" }, { 600, 338 }, {
	"(monitor_w-window_w-5)",
	"(monitor_h-window_h-5)",
})

hl.window_rule({
	name = "fix-xwayland-drags",
	match = {
		class = "^$",
		title = "^$",
		xwayland = true,
		float = true,
		fullscreen = false,
		pin = false,
	},

	no_focus = true,
})

hl.window_rule({
	name = "suppress-browser-maximize",
	match = { class = "^(helium|[fF]irefox)$" },
	suppress_event = "maximize",
})

hl.window_rule({
	name = "float-transparency",
	match = { float = true },
	opacity = "0.95 override 0.95 override",
})

hl.window_rule({
	name = "float-portal-gtk",
	match = { class = "^xdg-desktop-portal-gtk$" },
	float = true,
	center = true,
})

hl.window_rule({
	name = "float-file-dialogs",
	match = {
		class = "^nemo$",
		title = "^(Open.*Files?|Open [Ff]older.*|Save.*Files?|Save.*As|Save|All Files|.*wants to [open|save].*|[Cc]hoose.*)$",
	},
	float = true,
	center = true,
})

hl.window_rule({
	name = "float-share-picker",
	match = { title = "^Select what to share$" },
	float = true,
	center = true,
})

hl.window_rule({
	match = {
		class = "^Bitwarden$",
	},
	no_screen_share = true,
	float = true,
	center = true,
	size = { 1000, 800 },
	tag = "+floating-window",
})

hl.window_rule({
	name = "float-bitwarden-chromium",
	match = {
		class = ".*nngceckbapebfimnlniiiahkandclblb.*",
	},
	no_screen_share = true,
	float = true,
	center = true,
	tag = "+floating-window",
})
