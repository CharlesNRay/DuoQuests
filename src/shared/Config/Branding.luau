--[[
	Branding (ModuleScript, data only)
	Location: ReplicatedStorage > Shared > Config > Branding

	LogoImage: the Idle Party Quest logo (branding/logo.png, the same art as branding/icon.png) as a Roblox image, "rbxassetid://<id>". Upload branding/logo.png at
	create.roblox.com (Creator Hub > Development items > Decals/Images), then paste the id here. While it is empty the
	main menu shows the text title instead.
]]

return {
	-- 2026-12-13: the upload is a Decal id, and an ImageLabel cannot draw a decal id by itself ("Asset type does not match requested
	-- type" in Studio, an empty gap in the menu title): the rbxthumb form draws it (same as the skill icons)
	LogoImage = "rbxthumb://type=Asset&id=135719042027867&w=420&h=420",
}
