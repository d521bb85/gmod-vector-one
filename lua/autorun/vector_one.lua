-- Vector One | single-player Sandbox
if not game.SinglePlayer() or engine.ActiveGamemode() ~= "sandbox" then
    return
end
if SERVER then
    AddCSLuaFile()
    AddCSLuaFile("vectorone/terrain.lua")
    AddCSLuaFile("vectorone/timeline.lua")
    AddCSLuaFile("vectorone/flightdata.lua")
    AddCSLuaFile("vectorone/cameras.lua")
    AddCSLuaFile("vectorone/cockpit.lua")
    AddCSLuaFile("vectorone/structure.lua")
    include("vectorone/flight.lua")
else
    include("vectorone/structure.lua")
    include("vectorone/cockpit.lua")
end
