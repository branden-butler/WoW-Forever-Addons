-- Instantiate the production settings pages using lightweight WoW frame mocks.
local f=assert(io.open("ProfessionBarsForever/ProfessionBarsForever.lua"));local source=f:read("*a");f:close()
local function section(first,last)
 local a=assert(source:find(first,1,true));local b=assert(source:find(last,a,true));return source:sub(a,b-1)
end
local methods={}
function methods:SetColorTexture(...) self.color={...} end
function methods:SetTextColor(...) self.textColor={...} end
function methods:SetNormalTexture(value) assert(value~=nil,"nil template texture") end
function methods:SetPushedTexture(value) assert(value~=nil,"nil template texture") end
function methods:SetHighlightTexture(value) assert(value~=nil,"nil template texture") end
function methods:SetDisabledTexture(value) assert(value~=nil,"nil template texture") end
function methods:SetScript(key,fn) self.scripts[key]=fn end
function methods:SetParent(parent) self.parent=parent end
function methods:SetSize(w,h) self.width=w;self.height=h end
function methods:SetWidth(v) self.width=v end
function methods:SetHeight(v) self.height=v end
function methods:SetPoint(...) self.point={...} end
function methods:SetText(v) self.text=v;if self.font then self.font.text=v end end
function methods:GetText() return self.text or "" end
function methods:SetChecked(v) self.checked=v end
function methods:GetChecked() return self.checked end
function methods:SetEnabled(v) self.enabled=v end
function methods:IsEnabled() return self.enabled~=false end
function methods:HasFocus() return false end
function methods:IsShown() return self.shown and (not self.parent or self.parent:IsShown()) end
function methods:Show()
 local changed=not self.shown;self.shown=true
 if changed and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function methods:Hide()
 local changed=self.shown;self.shown=false
 if changed and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function methods:SetShown(v) if v then self:Show() else self:Hide() end end
local frame
frame=function(parent)
 return setmetatable({parent=parent,shown=true,scripts={}}, {__index=function(_,key)
  if methods[key] then return methods[key] end
  if key:match("^[A-Z]") then return function() end end
 end})
end
function methods:CreateFontString() return frame(self) end
function methods:CreateTexture() return frame(self) end
function methods:SetFontString(font) self.font=font end
function methods:GetFontString() self.font=self.font or frame(self);return self.font end
local root=frame()
local env={
 UnitClass=function() return "Mage","MAGE" end,
 RAID_CLASS_COLORS={MAGE={r=0.25,g=0.78,b=0.92},WARRIOR={r=0.78,g=0.61,b=0.43}},
 UIParent=root,UISpecialFrames={},CreateFrame=function(_,_,parent) return frame(parent) end,
 UIDropDownMenu_SetWidth=function() end,UIDropDownMenu_Initialize=function(frame,callback) frame.initialize=callback end,
 UIDropDownMenu_SetText=function(frame,text) frame.selection=text end,
 UIDropDownMenu_CreateInfo=function() return {} end,UIDropDownMenu_AddButton=function() end,
 CloseDropDownMenus=function() end,
 PBFDB={mode="compact",width=240,barScale=1,barOpacity=1,panelOpacity=1,barFontSize=12,headerFontSize=12,
 hiddenBars={},displayStyle="classic",displayFont="default"},
 PBFAccountDB={},PBFSetupProfiles={List=function() return {} end},
 displayStyleOrder={"classic","tracker"},displayStyles={classic={name="Classic"},tracker={name="Modern Tracker"}},
 displayFonts={{key="default",name="Default"}},displayColors={{key="style",name="Default"}},barPalettes={{key="style",name="Default"}},
 currentDisplayStyle=function() return {name="Classic"} end,panelBackgroundColor=function() return {0.1,0.1,0.1} end,
 orderedVisibleSkills=function() return {{name="Cooking",group=2},{name="Fishing",group=2}} end,
 redraw=function() end,scanSkills=function() end,placeMinimapButton=function() end,
 panel=frame(),setPosition=function() end,bars={}
}
local code="local settings,barPicker\n"..section("local function makeButton(","-- Upgrade summary")..
 section("-- Settings UI and minimap launcher","placeMinimapButton=function()")..
 "\ncreateSettings();createBarPicker();return {get=function() return settings end,bars=function() return barPicker end}"
local chunk=assert(loadstring(code));setfenv(chunk,setmetatable(env,{__index=_G}));local api=chunk()
local settings=api.get()
assert(not settings:IsShown() and settings.width==660 and settings.height==600)
settings:Show()
assert(settings.selectedPage=="general" and settings.pages.general:IsShown())
for _,key in ipairs({"appearance","bars","setups","general","bars","appearance"}) do
 settings:selectPage(key)
 local count=0
 for pageKey,page in pairs(settings.pages) do
  assert(page.parent==settings.content)
  if page:IsShown() then count=count+1;assert(pageKey==key) end
 end
 assert(count==1 and settings.selectedPage==key)
end
settings:Hide()
for _,page in pairs(settings.pages) do assert(not page:IsShown()) end
settings:Show();assert(settings.selectedPage=="appearance" and settings.pages.appearance:IsShown())
settings:selectPage("bars")
assert(api.bars().rows[1].label.text=="Cooking")
assert(not api.bars().rows[1].up.enabled and api.bars().rows[1].down.enabled)
assert(not api.bars().rows[2].down.enabled)
assert(env.UISpecialFrames[1]=="PBFSettingsFrame")
settings:selectPage("general")
local check=settings.pages.general.checks[1].button
check:SetChecked(true);check.scripts.OnClick(check)
assert(env.PBFDB.weapons==true)
print("Single settings window, lazy tab navigation, visibility and live controls tests passed")

-- Launcher construction must precede settings so an option-panel error cannot remove it.
local init=section("local function initialize()","-- Forever uses a modern client")
assert(init:find("createMinimapButton()",1,true)<init:find("createSettings()",1,true))
for key,tab in pairs(settings.tabs) do
 assert(tab:GetFontString() and tab:GetFontString().text~="")
end
assert(settings.pages.general.numericInputs[1]:GetText()=="240")
assert(settings.pages.appearance.dropdowns[1].dropdown.selection=="Default")
print("Standalone button labels, populated tabs and launcher-first startup tests passed")

settings:selectPage("general")
assert(settings.tabs.general:GetFontString().textColor[1]==0.25)
assert(settings.tabs.general.accent.color[3]==0.92)
assert(settings.divider.color[2]==0.78)
env.UnitClass=function() return "Warrior","WARRIOR" end
settings:selectPage("appearance")
assert(settings.tabs.appearance:GetFontString().textColor[1]==0.78)
assert(settings.divider.color[3]==0.43)
assert(settings.tabs.general:GetFontString().textColor[1]==0.82)
env.C_ClassColor={GetClassColor=function() return {r=0.1,g=0.2,b=0.3} end}
settings:selectPage("bars")
assert(settings.divider.color[1]==0.1)
env.C_ClassColor=nil;env.RAID_CLASS_COLORS=nil
settings:selectPage("general");assert(settings.divider.color[1]==0.82)
print("Current-character class accents, class API fallback and unselected tab colors passed")
