--!strict
-- Tokens visuales de NyxAnimations (paleta "Obsidian" de reference.md).
-- Provisional en el plugin: se unificará en shared/ui cuando se integren las ramas.

export type Theme = {
	Background: Color3,
	Panel: Color3,
	Surface: Color3,
	SurfaceHover: Color3,
	SurfaceActive: Color3,
	Border: Color3,
	Text: Color3,
	TextMuted: Color3,
	Accent: Color3,
	AccentMuted: Color3,
	AccentText: Color3,
	Error: Color3,
	Font: Enum.Font,
	Spacing: number,
	RadiusSmall: number,
	RadiusMedium: number,
	RadiusLarge: number,
	RowHeight: number,
}

local Theme: Theme = {
	Background = Color3.fromHex("#101114"),
	Panel = Color3.fromHex("#191B20"),
	Surface = Color3.fromHex("#24272E"),
	SurfaceHover = Color3.fromHex("#2D313A"),
	SurfaceActive = Color3.fromHex("#323642"),
	Border = Color3.fromHex("#363A44"),
	Text = Color3.fromHex("#E8EAF0"),
	TextMuted = Color3.fromHex("#A0A7B5"),
	Accent = Color3.fromHex("#A78BFA"), -- AnimationAccent
	AccentMuted = Color3.fromHex("#7C5FD3"),
	AccentText = Color3.fromHex("#101114"),
	Error = Color3.fromHex("#F87171"),
	Font = Enum.Font.BuilderSans,
	Spacing = 4,
	RadiusSmall = 4,
	RadiusMedium = 6,
	RadiusLarge = 10,
	RowHeight = 28,
}

return Theme
