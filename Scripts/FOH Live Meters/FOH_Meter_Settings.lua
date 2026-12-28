-- @description FOH Live Meters settings
local folder=debug.getinfo(1,"S").source:sub(2):match("^(.*[/\\])")
local script=loadfile(folder.."FOH_Live_Meters_Native.lua")
if not script then script=assert(loadfile(folder.."FOH_Live_Meters.lua")) end
script("settings")
