-- Combat hiding is independent of saved visibility and is respected by every redraw.
local file=assert(io.open("ProfessionBarsForever/ProfessionBarsForever.lua"))
local source=file:read("*a");file:close()
local function section(first,last)
 local a=assert(source:find(first,1,true));local b=assert(source:find(last,a,true));return source:sub(a,b-1)
end
local function frame()
 return {shown=true,Hide=function(self) self.shown=false end,Show=function(self) self.shown=true end}
end
local panel,bar,header,tooltip=frame(),frame(),frame(),frame()
local owner=bar
function tooltip:GetOwner() return owner end
local fighting=false
local env=setmetatable({PBFDB={hideInCombat=false,hiddenBars={Fishing=true},mode="compact"},
 panel=panel,bars={Cooking=bar},groupHeaders={header},GameTooltip=tooltip,
 InCombatLockdown=function() return fighting end,UnitAffectingCombat=function() return false end},{__index=_G})
local chunk=assert(loadstring(section("local function hideBarsForCombat()","redraw=function()").."\nreturn hideBarsForCombat"))
setfenv(chunk,env);local hide=chunk()
fighting=true;assert(not hide() and panel.shown and bar.shown)
env.PBFDB.hideInCombat=true;assert(hide())
assert(not panel.shown and not bar.shown and not header.shown and not tooltip.shown)
assert(env.PBFDB.hiddenBars.Fishing)
env.PBFDB.mode="individual";panel:Show();bar:Show();tooltip:Show();owner={}
assert(hide() and not bar.shown and tooltip.shown)
fighting=false;assert(not hide())
env.InCombatLockdown=nil;env.UnitAffectingCombat=function() return true end
assert(hide()) -- reload/client fallback path
env.PBFDB.hideInCombat=false;assert(not hide()) -- toggle during combat
assert(source:find("if hideBarsForCombat() then return end",1,true))
assert(source:find('safeRegister("PLAYER_REGEN_DISABLED")',1,true))
assert(source:find('safeRegister("PLAYER_REGEN_ENABLED")',1,true))
-- Drive real event routing: hide on entry, restore on exit using current preferences.
local eventFrame={SetScript=function(self,_,fn) self.onEvent=fn end}
env.events=eventFrame;env.initialized=true;env.PBFDB.hideInCombat=true
env.InCombatLockdown=function() return fighting end
env.UnitAffectingCombat=function() return false end
env.redraw=function()
 if not hide() then bar:Show();if env.PBFDB.mode=="compact" then panel:Show() end end
end
chunk=assert(loadstring(section('events:SetScript("OnEvent"',"-- Low-frequency refresh")))
setfenv(chunk,env);chunk()
fighting=true;eventFrame.onEvent(eventFrame,"PLAYER_REGEN_DISABLED");assert(not bar.shown)
env.PBFDB.mode="compact"
fighting=false;eventFrame.onEvent(eventFrame,"PLAYER_REGEN_ENABLED");assert(bar.shown and panel.shown)
dofile("ProfessionBarsForever/SetupProfiles.lua")
local account={}
PBFSetupProfiles:Save(account,{hideInCombat=true},"Combat")
local alt={};PBFSetupProfiles:Load(account,alt,"Combat");assert(alt.hideInCombat==true)
print("Combat hide, restore, preference preservation and saved setup tests passed")
