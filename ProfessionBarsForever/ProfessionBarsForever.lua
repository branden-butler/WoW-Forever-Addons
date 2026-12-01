-- ProfessionBars Forever 1.0.0-beta.1 - profession and skill progress bars for WoW Forever (client 1.60.1 profession API compatible).
local ADDON = "ProfessionBarsForever"
local skills, bars, lastValues = {}, {}, {}
local activeCraftProfession=nil
local liveRecipes={} -- live recipe list; acquisition sources are not bundled
local viewedCharacterKey=nil
local function viewedProfile()
 return PBFCharacterStore and PBFCharacterStore:Get(viewedCharacterKey)
end
local function viewedSkills()
 local p=viewedProfile()
 return p and p.skills or skills
end
local function viewingCurrentCharacter()
 return not viewedCharacterKey or viewedCharacterKey==PBFCharacterStore.currentKey
end
local recipeSources=PBFRecipeSources or {} -- verified metadata keyed by spell ID or normalized recipe name
local function recipeMetadata(id,name)
 return recipeSources[id] or (name and recipeSources[string.lower(name)]) or {}
end
local panel, browser, browserText, titleText, settings, minimapButton, barPicker
local showRecipeFinder, toggleRecipeFinder -- assigned after the browser is defined
local placeMinimapButton -- settings callbacks use the same visibility/geometry handler
local professions = {
 ["Alchemy"]=true,["Blacksmithing"]=true,["Enchanting"]=true,["Engineering"]=true,
 ["Herbalism"]=true,["Leatherworking"]=true,["Mining"]=true,["Skinning"]=true,
 ["Tailoring"]=true,["Cooking"]=true,["Fishing"]=true,["First Aid"]=true,
 ["Jewelcrafting"]=true,["Inscription"]=true,["Poisons"]=true,["Comprehension"]=true
}
-- Gathering professions have a resource view rather than a conventional recipe catalog.
-- Mining can additionally have smelting recipes; gathering utility/camp crafts
-- are displayed only if confirmed by an actual profession scan.
local gatheringProfessions={Herbalism=true,Mining=true,Skinning=true,Fishing=true}
local gatheringNotes={
 Herbalism="Gather herbs in the world. Resource skill thresholds and zones are pending verified Forever data.",
 Mining="Mine ore and stone nodes. Smelting and other learned crafts appear below if discovered by a profession scan. Node thresholds and zones are pending verification.",
 Skinning="Skin eligible creatures. Creature skill thresholds and zones are pending verified Forever data.",
 Fishing="Catch fish in open water and fishing pools. Catch locations and skill thresholds are pending verified Forever data."
}
local weaponNames = { ["Swords"]=true,["Two-Handed Swords"]=true,["Axes"]=true,["Two-Handed Axes"]=true,
 ["Maces"]=true,["Two-Handed Maces"]=true,["Daggers"]=true,["Staves"]=true,["Polearms"]=true,
 ["Bows"]=true,["Crossbows"]=true,["Guns"]=true,["Thrown"]=true,["Wands"]=true,
 ["Unarmed"]=true,["Defense"]=true,["Fist Weapons"]=true }
local colors = {Alchemy={0.57,0.72,0.93},Mining={0.78,0.62,0.36},Engineering={0.83,0.53,0.27},
 Herbalism={0.35,0.74,0.40},Cooking={0.89,0.56,0.28},Fishing={0.35,0.62,0.88},
 ["First Aid"]={0.50,0.79,0.69},Enchanting={0.73,0.48,0.88}}
-- Classic-era upgrade references; NOT confirmed as WoW Forever rules or NPC availability.
-- Data is kept separate from the recipe catalog. Never invent coordinates.
local rankGuides={}
local function ranks(expertMethod,expertDetail,artisanMethod,artisanDetail,artisanSkill)
 return {
  {cap=75,rank="Journeyman",required=50,nextCap=150,method="Profession trainer",detail="Visit a profession trainer."},
  {cap=150,rank="Expert",required=125,nextCap=225,method=expertMethod or "Profession trainer",detail=expertDetail or "Visit an eligible profession trainer."},
  {cap=225,rank="Artisan",required=artisanSkill or 200,nextCap=300,method=artisanMethod or "Advanced trainer",detail=artisanDetail or "Find an eligible Artisan profession trainer."},
 }
end
for _,name in ipairs({"Alchemy","Blacksmithing","Enchanting","Engineering","Herbalism","Leatherworking","Mining","Skinning","Tailoring"}) do
 rankGuides[name]=ranks()
end
rankGuides.Alchemy[3].detail="Classic: Kylanna Windwhisper (Alliance, Feralas) / Rogvar (Horde, Swamp of Sorrows)."
rankGuides.Blacksmithing[3].detail="Classic: Brikk Keencraft (Booty Bay, Stranglethorn Vale)."
rankGuides.Enchanting[3].detail="Classic: Annora (Uldaman)."
rankGuides.Engineering[3].detail="Classic: Buzzek Bracketswing (Gadgetzan, Tanaris)."
rankGuides.Leatherworking[3].detail="Classic: Drakk Stonehand (Alliance, Hinterlands) / Hahrana Ironhide (Horde, Feralas)."
rankGuides.Tailoring[3].detail="Classic: Timothy Worthington (Alliance, Dustwallow Marsh) / Daryl Stack (Horde, Hillsbrad Foothills)."
rankGuides.Cooking=ranks("Expert Cookbook","Classic: Shandrina (Alliance, Ashenvale) / Wulan (Horde, Desolace).","Clamlette Surprise quest","Classic: Dirge Quikcleave (Gadgetzan, Tanaris); level 35 required.",225)
rankGuides["First Aid"]=ranks("Expert First Aid - Under Wraps book","Classic: Deneb Walker (Alliance, Arathi Highlands) / Balai Lok'Wein (Horde, Dustwallow Marsh).","Triage quest","Classic: Triage quest; level 35 required.",225)
rankGuides.Fishing=ranks("Expert Fishing - The Bass and You book","Classic: Old Man Heming (Booty Bay, Stranglethorn Vale).","Nat Pagle fishing quest","Classic: Nat Pagle (Dustwallow Marsh); check level requirements.",225)
-- Forever may include extra professions. Do not assert Classic rank rules for them.
-- Same-zone positions can be compared directly. Other zones are NOT assigned fake distances.
local function playerMapPosition()
 if C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition then
  local ok,map=pcall(C_Map.GetBestMapForUnit,"player")
  if ok and map then
   local good,pos=pcall(C_Map.GetPlayerMapPosition,map,"player")
   if good and pos and pos.x and pos.y then return map,pos.x*100,pos.y*100 end
  end
 end
 if GetCurrentMapAreaID and GetPlayerMapPosition then
  local ok,map=pcall(GetCurrentMapAreaID)
  local good,x,y=pcall(GetPlayerMapPosition,"player")
  if ok and good and map and x and y and x>0 and y>0 then return map,x*100,y*100 end
 end
end
local function orderedTrainers(name,cap)
 local faction=UnitFactionGroup and UnitFactionGroup("player") or nil
 local map,x,y=playerMapPosition()
 local matches={}
 for _,e in ipairs(PBFTrainerData or {}) do
  if e.profession==name and e.cap==cap and (e.faction=="Both" or e.faction==faction) then
   local same=map and e.mapID and tonumber(e.mapID)==tonumber(map) and x and y and e.x and e.y
   local d=same and ((x-e.x)^2+(y-e.y)^2) or nil
   matches[#matches+1]={entry=e,distance=d}
  end
 end
 table.sort(matches,function(a,b)
  if (a.distance~=nil)~=(b.distance~=nil) then return a.distance~=nil end
  if a.distance and b.distance and a.distance~=b.distance then return a.distance<b.distance end
  local af=a.entry.confidence=="Forever documented";local bf=b.entry.confidence=="Forever documented"
  if af~=bf then return af end
  return (a.entry.npc or "")<(b.entry.npc or "")
 end)
 return matches
end
local function nextTrainerCap(name,skill)
 local guides=rankGuides[name];if not guides or not skill then return nil end
 local cap=tonumber(skill.max) or 0
 for _,rank in ipairs(guides) do if cap<=rank.cap then return rank.nextCap end end
end
local function addRankTooltip(name,skill)
 if not skill or skill.kind=="weapon" then return end
 local guides=rankGuides[name]
 if not guides then GameTooltip:AddLine("Upgrade guide: not verified for Forever",0.95,0.77,0.40);return end
 local currentCap=tonumber(skill.max) or 0;local current=tonumber(skill.value) or 0
 local nextRank
 for _,rank in ipairs(guides) do if currentCap<=rank.cap then nextRank=rank;break end end
 if not nextRank then GameTooltip:AddLine("No further rank listed",0.65,0.85,0.65);return end
 GameTooltip:AddLine("Next: "..nextRank.rank.." ("..nextRank.nextCap.." cap)",1,0.82,0.28)
 local remaining=math.max(0,nextRank.required-current)
 if remaining>0 then GameTooltip:AddLine("Skill: "..nextRank.required.." needed ("..remaining.." to go)",1,0.65,0.35)
 else GameTooltip:AddLine("Skill: "..nextRank.required.." threshold met",0.4,1,0.5) end
 GameTooltip:AddLine("Get it: "..nextRank.method,0.9,0.9,0.8)
 local matches=orderedTrainers(name,nextRank.nextCap)
 if #matches==0 then GameTooltip:AddLine(nextRank.detail,0.83,0.83,0.83,true);return end
 GameTooltip:AddLine("Trainer locations (same-zone first):",1,0.78,0.38)
 local classic=false
 for i=1,math.min(3,#matches) do
  local t=matches[i];local e=t.entry
  if e.confidence~="Forever documented" then classic=true end
  local label=(e.x and e.y) and string.format("%s - %s (%.1f, %.1f)",e.npc,e.zone,e.x,e.y) or (e.npc.." - "..e.zone)
  if t.distance then label=label.." [same zone]" end
  GameTooltip:AddLine(label,0.86,0.86,0.79,true)
 end
 if #matches>3 then GameTooltip:AddLine("+"..(#matches-3).." more: Alt+right-click for full list",0.7,0.7,0.7) end
 if classic then GameTooltip:AddLine("Classic reference - needs Forever confirmation",1,0.55,0.35) end
end
local function chat(s)
 if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cffffd27fPBF:|r "..s) end
end
-- Classic map IDs: these are references and may differ on custom clients.
local trainerMapIDs={ ["Orgrimmar"]=1454,["Thunder Bluff"]=1456,["Undercity"]=1458,
 ["Stormwind City"]=1453,["Ironforge"]=1455,["Darnassus"]=1457,
 ["Dustwallow Marsh"]=1445,["Durotar"]=1411,["Arathi Highlands"]=1417,["Swamp of Sorrows"]=1435 }
-- TomTom is an optional integration; no dependency or bundled code.
local function hasTomTom()
 return type(TomTom)=="table" and type(TomTom.AddWaypoint)=="function"
end
local function trainerDescription(e)
 return (e.npc or "Unknown trainer").." - "..(e.zone or "Unknown zone")..((e.x and e.y) and string.format(" (%.1f, %.1f)",e.x,e.y) or " (coordinates unavailable)")
end
local function waypointForEntry(e,name)
 if not e then return end
 local description=trainerDescription(e)
 if not hasTomTom() then chat(description.." | TomTom is optional and not enabled.");return end
 local mapID=tonumber(e.mapID or trainerMapIDs[e.zone])
 if not mapID or not tonumber(e.x) or not tonumber(e.y) then
  chat(description.." | Cannot set waypoint: destination map or coordinates unavailable.");return
 end
 local ok,result=pcall(function()
  return TomTom:AddWaypoint(mapID,tonumber(e.x)/100,tonumber(e.y)/100,{title=(e.npc or "Trainer").." ("..name..")",persistent=false})
 end)
 if not ok then chat(description.." | TomTom could not set this waypoint (map "..mapID..").");return end
 if result==false or result==nil then
  chat(description.." | TomTom did not confirm waypoint creation (map "..mapID..").");return
 end
 chat("Waypoint requested: "..description)
end
local function waypointForProfession(name,skill)
 if not hasTomTom() then return end
 local cap=nextTrainerCap(name,skill)
 local ranked=cap and orderedTrainers(name,cap) or {}
 if #ranked>0 then waypointForEntry(ranked[1].entry,name) else chat("No trainer destination available for "..name) end
end

-- Independent window placement, focus, and saved positions (character-specific).
local windowFocusLevel=120
local floatingWindows={}
local function focusFloatingWindow(frame)
 -- WoW frame strata outranks frame level. Move the previously focused window
 -- back to DIALOG, then promote the requested one above all DIALOG children.
 for _,other in pairs(floatingWindows) do
  if other ~= frame then other:SetFrameStrata("DIALOG") end
 end
 frame:SetFrameStrata("FULLSCREEN_DIALOG")
 windowFocusLevel=windowFocusLevel+2
 frame:SetFrameLevel(windowFocusLevel)
end
local function setupFloatingWindow(frame,key,defaultX,defaultY)
 floatingWindows[key]=frame
 frame:SetClampedToScreen(true)
 frame:SetClampRectInsets(0,0,0,0)
 frame:ClearAllPoints()
 local pos=PBFDB and PBFDB.windowPositions and PBFDB.windowPositions[key]
 if type(pos)=="table" and type(pos.x)=="number" and type(pos.y)=="number" then
  frame:SetPoint("CENTER",UIParent,"BOTTOMLEFT",pos.x,pos.y)
 else
  frame:SetPoint("CENTER",UIParent,"CENTER",defaultX,defaultY)
 end
 frame:SetScript("OnMouseDown",function(self)
  focusFloatingWindow(self)
 end)
 frame:SetScript("OnDragStart",function(self)
  focusFloatingWindow(self)
  self:StartMoving()
 end)
 frame:SetScript("OnDragStop",function(self)
  self:StopMovingOrSizing()
  local x,y=self:GetCenter()
  if x and y and PBFDB then
   PBFDB.windowPositions=PBFDB.windowPositions or {}
   PBFDB.windowPositions[key]={x=x,y=y}
  end
 end)
 frame:HookScript("OnShow",function(self)
  focusFloatingWindow(self)
 end)
end

-- The directory remains fully functional with no TomTom installed.
local trainerDirectory, trainerDirectoryRows, trainerDirectoryTitle, trainerDirectoryInfo
local trainerDirectoryProfession=nil
local trainerDirectoryOffset=0
local function refreshTrainerDirectory()
 if not trainerDirectory or not trainerDirectoryProfession then return end
 local name=trainerDirectoryProfession
 -- Unlearned professions list the trainers that teach the first rank (75 cap).
 local cap=skills[name] and nextTrainerCap(name,skills[name]) or (not skills[name] and 75 or nil)
 local entries=cap and orderedTrainers(name,cap) or {}
 trainerDirectoryTitle:SetText("Trainer Directory - "..name)
 trainerDirectoryInfo:SetText(#entries.." matching locations | same-zone first | coordinates shown | TomTom optional")
 local maxOffset=math.max(0,#entries-10)
 trainerDirectoryOffset=math.min(math.max(0,trainerDirectoryOffset),maxOffset)
 for i,row in ipairs(trainerDirectoryRows) do
  local match=entries[i+trainerDirectoryOffset]
  if match then
   local e=match.entry
   row.entry=e
   local suffix=match.distance and string.format(" | same zone: %.1f map units",math.sqrt(match.distance)) or ""
   local origin=e.confidence=="Forever documented" and "Forever" or "Classic ref"
   local coords=(type(e.x)=="number" and type(e.y)=="number") and string.format(" (%.1f, %.1f)",e.x,e.y) or " (coordinates unavailable)"
   row.text:SetText(string.format("%s | %s%s | %s",e.npc or "Unknown trainer",e.zone or "Unknown zone",coords,origin))
   row:Show()
  else row.entry=nil;row:Hide() end
 end
 trainerDirectory.prev:SetEnabled(trainerDirectoryOffset>0)
 trainerDirectory.next:SetEnabled(trainerDirectoryOffset<maxOffset)
end
local function showTrainerDirectory(name)
 if not trainerDirectory then
  local f=CreateFrame("Frame","PBFTrainerDirectory",UIParent,"BackdropTemplate")
  f:SetSize(590,415);f:SetFrameStrata("DIALOG")
  f:SetBackdrop({bgFile="Interface\\DialogFrame\\UI-DialogBox-Background",edgeFile="Interface\\DialogFrame\\UI-DialogBox-Border",tile=true,tileSize=32,edgeSize=32,insets={left=10,right=10,top=10,bottom=10}})
  f:EnableMouse(true);f:SetMovable(true);f:RegisterForDrag("LeftButton")
  setupFloatingWindow(f,"trainerDirectory",225,90)
  local heading=f:CreateFontString(nil,"OVERLAY","GameFontNormalLarge");heading:SetPoint("TOP",0,-22)
  trainerDirectoryTitle=heading
  local info=f:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall");info:SetPoint("TOP",0,-52)
  trainerDirectoryInfo=info
  local close=CreateFrame("Button",nil,f,"UIPanelCloseButton");close:SetPoint("TOPRIGHT",-8,-8)
  trainerDirectoryRows={}
  for i=1,10 do
   local row=CreateFrame("Button",nil,f,"UIPanelButtonTemplate")
   row:SetSize(550,27);row:SetPoint("TOP",0,-74-(i-1)*28)
   row:SetText("")
   row.text=row:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
   row.text:SetPoint("LEFT",row,"LEFT",10,0);row.text:SetPoint("RIGHT",row,"RIGHT",-10,0)
   row.text:SetJustifyH("LEFT")
   row:SetScript("OnClick",function(self)
    if not self.entry then return end
    if hasTomTom() then waypointForEntry(self.entry,trainerDirectoryProfession)
    else chat(trainerDescription(self.entry)) end
   end)
   row:SetScript("OnEnter",function(self)
    if not self.entry then return end
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip:AddLine(self.entry.npc)
    GameTooltip:AddLine(self.entry.zone..((self.entry.x and self.entry.y) and string.format(" (%.1f, %.1f)",self.entry.x,self.entry.y) or ""),1,1,1)
    GameTooltip:AddLine(self.entry.confidence or "Source unknown",0.8,0.8,0.8)
    GameTooltip:AddLine(hasTomTom() and "Click: request optional TomTom waypoint" or "Click: print trainer location in chat",0.7,1,0.7)
    GameTooltip:Show()
   end)
   row:SetScript("OnLeave",function()GameTooltip:Hide()end)
   trainerDirectoryRows[i]=row
  end
  local prev=CreateFrame("Button",nil,f,"UIPanelButtonTemplate");prev:SetSize(95,24);prev:SetPoint("BOTTOM",-65,19);prev:SetText("Previous")
  local next=CreateFrame("Button",nil,f,"UIPanelButtonTemplate");next:SetSize(95,24);next:SetPoint("BOTTOM",65,19);next:SetText("Next")
  prev:SetScript("OnClick",function()trainerDirectoryOffset=trainerDirectoryOffset-10;refreshTrainerDirectory()end)
  next:SetScript("OnClick",function()trainerDirectoryOffset=trainerDirectoryOffset+10;refreshTrainerDirectory()end)
  f.prev=prev;f.next=next
  f:SetScript("OnShow",refreshTrainerDirectory)
  trainerDirectory=f
 end
 trainerDirectoryProfession=name;trainerDirectoryOffset=0
 refreshTrainerDirectory();trainerDirectory:Show();focusFloatingWindow(trainerDirectory)
end

-- Display styles are separate from character data and layout preferences.
local displayStyles={
 classic={name="Classic",panelBG="Interface\\Tooltips\\UI-Tooltip-Background",panelEdge="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=12,
  panelColor={0.07,0.09,0.13,0.90},panelBorder={0.65,0.60,0.51,1},
  barTexture="Interface\\TargetingFrame\\UI-StatusBar",barColor={0.055,0.065,0.075,0.95},barBorder={0.55,0.47,0.32,0.95},
  titleColor={1,0.82,0},headingColor={1,0.82,0}},
 tracker={name="Modern Tracker",panelBG="Interface\\Buttons\\WHITE8X8",panelEdge="Interface\\Buttons\\WHITE8X8",edgeSize=1,
  panelColor={0.07,0.10,0.12,0.85},panelBorder={0.23,0.29,0.31,1},
  barTexture="Interface\\Buttons\\WHITE8X8",barColor={0.035,0.045,0.05,0.90},barBorder={0.24,0.29,0.31,0.95},
  titleColor={0.95,0.95,0.90},headingColor={0.72,0.73,0.66},uppercase=true,accent=true}
}
local displayStyleOrder={"classic","tracker"}
local function currentDisplayStyle()
 return displayStyles[PBFDB.displayStyle] or displayStyles.classic
end
local displayFonts={
 {key="default",name="Blizzard Default"},
 {key="friz",name="Friz Quadrata",path="Fonts\\FRIZQT__.TTF"},
 {key="arial",name="Arial Narrow",path="Fonts\\ARIALN.TTF"},
 {key="morpheus",name="Morpheus",path="Fonts\\MORPHEUS.TTF"},
 {key="skurri",name="Skurri",path="Fonts\\skurri.ttf"}
}
local displayColors={
 {key="style",name="Style default"},
 {key="white",name="White",rgb={1,1,1}},
 {key="gold",name="Blizzard Gold",rgb={1,0.82,0}},
 {key="green",name="Soft Green",rgb={0.60,0.90,0.65}},
 {key="blue",name="Ice Blue",rgb={0.65,0.82,1}},
 {key="gray",name="Light Gray",rgb={0.78,0.78,0.78}},
 {key="ivory",name="Ivory",rgb={1,0.96,0.82}},
 {key="amber",name="Amber",rgb={1,0.75,0.35}},
 {key="cyan",name="Pale Cyan",rgb={0.72,1,1}},
 {key="lavender",name="Lavender",rgb={0.88,0.80,1}},
 {key="rose",name="Soft Rose",rgb={1,0.78,0.82}}
}
local barPalettes={
 {key="style",name="Style default"},
 {key="profession",name="Original Profession"},
 {key="textures",name="Profession Textures"},
 {key="dark",name="Dark Profession"},
 {key="steel",name="Slate",rgb={0.19,0.24,0.30}},
 {key="navy",name="Midnight Blue",rgb={0.08,0.20,0.34}},
 {key="forest",name="Forest Green",rgb={0.08,0.25,0.17}},
 {key="wine",name="Burgundy",rgb={0.29,0.09,0.14}},
 {key="purple",name="Deep Purple",rgb={0.22,0.13,0.32}},
 {key="bronze",name="Dark Bronze",rgb={0.29,0.20,0.08}}
}
local function displayBarColor(base)
 local key=PBFDB.barPalette or "style"
 if key=="style" then key=PBFDB.displayStyle=="tracker" and "dark" or "profession" end
 if key=="textures" then key="dark" end
 if key=="dark" then return {base[1]*0.38,base[2]*0.38,base[3]*0.38} end
 for _,palette in ipairs(barPalettes) do if palette.key==key and palette.rgb then return palette.rgb end end
 return base
end
-- Native profession fills are flipbook atlases. Crop one 34px frame, not the whole sheet.
local function applyProfessionTexture(fill,name)
 if PBFDB.barPalette~="textures" or not C_Texture or type(C_Texture.GetAtlasInfo)~="function" then return false end
 local atlas="Skillbar_Fill_Flipbook_"..name:gsub("%s","")
 local ok,info=pcall(C_Texture.GetAtlasInfo,atlas)
 if not ok or type(info)~="table" or type(info.height)~="number" or info.height<34 then return false end
 local l,r,t,b=info.leftTexCoord,info.rightTexCoord,info.topTexCoord,info.bottomTexCoord
 if type(l)~="number" or type(r)~="number" or type(t)~="number" or type(b)~="number" then return false end
 local applied=pcall(fill.SetAtlas,fill,atlas,false)
 if not applied then return false end
 fill:SetTexCoord(l,l+(r-l)/2,t,t+(b-t)*34/info.height)
 fill:SetVertexColor(0.75,0.75,0.75)
 return true
end
local function displayText(text,heading)
 if PBFDB.fontCase=="uppercase" or (PBFDB.fontCase~="normal" and heading and currentDisplayStyle().uppercase) then
  return string.upper(text)
 end
 return text
end
local function applyDisplayFont(text,size,color)
 local path,flags="Fonts\\FRIZQT__.TTF",""
 if GameFontHighlightSmall and type(GameFontHighlightSmall.GetFont)=="function" then
  local defaultPath,_,defaultFlags=GameFontHighlightSmall:GetFont()
  path=defaultPath or path;flags=defaultFlags or flags
 end
 local fallback=path
 for _,font in ipairs(displayFonts) do if font.key==PBFDB.displayFont then path=font.path or path;break end end
 if text:SetFont(path,size,flags)==false then text:SetFont(fallback,size,flags) end
 for _,preset in ipairs(displayColors) do
  if preset.key==PBFDB.fontColor and preset.rgb then color=preset.rgb;break end
 end
 text:SetTextColor(unpack(color))
 text:SetShadowColor(0,0,0,1);text:SetShadowOffset(1,-1)
end
local function restoreBarBorder(bar)
 local c=currentDisplayStyle().barBorder
 bar:SetBackdropBorderColor(c[1],c[2],c[3],c[4])
end
local function panelBackgroundColor()
 local saved=PBFDB.panelBackgroundColor
 if type(saved)=="table" then
  local valid=true
  for i=1,3 do
   local value=saved[i]
   if type(value)~="number" or value~=value or value<0 or value>1 then valid=false;break end
  end
  if valid then return {saved[1],saved[2],saved[3],currentDisplayStyle().panelColor[4]},true end
 end
 return currentDisplayStyle().panelColor,false
end
local function choosePanelBackground(onChange)
 if not ColorPickerFrame then
  local load=(C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
  if type(load)=="function" then pcall(load,"Blizzard_ColorPickerFrame") end
 end
 local picker=ColorPickerFrame
 if not picker or type(picker.SetupColorPickerAndShow)~="function" then return false end
 -- Finish an existing picker session before capturing this session's initial value.
 if picker:IsShown() and type(picker.OnCancel)=="function" then picker:OnCancel() end
 local db=PBFDB
 local previous=db.panelBackgroundColor
 local restore=type(previous)=="table" and {previous[1],previous[2],previous[3]} or nil
 local c=panelBackgroundColor()
 picker:SetupColorPickerAndShow({
  r=c[1],g=c[2],b=c[3],hasOpacity=false,
  swatchFunc=function()
   local r,g,b=picker:GetColorRGB()
   db.panelBackgroundColor={r,g,b}
   onChange()
  end,
  cancelFunc=function()
   db.panelBackgroundColor=restore
   onChange()
  end
 })
 return true
end
local function applyDisplayStyle()
 local style=currentDisplayStyle()
 local background,custom=panelBackgroundColor()
 panel:SetBackdrop({bgFile=custom and "Interface\\Buttons\\WHITE8X8" or style.panelBG,edgeFile=style.panelEdge,tile=true,tileSize=16,edgeSize=style.edgeSize,
  insets={left=3,right=3,top=3,bottom=3}})
 local c,b=background,style.panelBorder
 panel:SetBackdropColor(c[1],c[2],c[3],c[4]*PBFDB.panelOpacity)
 panel:SetBackdropBorderColor(b[1],b[2],b[3],b[4]*PBFDB.panelOpacity)
 applyDisplayFont(titleText,PBFDB.headerFontSize or 12,style.titleColor)
 if panel.titleAccent then
  panel.titleAccent:SetShown(style.accent and PBFDB.showTitle and titleText:IsShown() or false)
  panel.titleAccent:SetAlpha(PBFDB.panelOpacity)
  panel.titleAccent:ClearAllPoints()
  panel.titleAccent:SetPoint("TOPLEFT",panel,"TOPLEFT",10,-((PBFDB.headerFontSize or 12)+14))
  panel.titleAccent:SetPoint("TOPRIGHT",panel,"TOPRIGHT",-10,-((PBFDB.headerFontSize or 12)+14))
 end
end
local function defaults()
 if type(PBFDB)~="table" then PBFDB={} end
 if not PBFDB.mode then PBFDB.mode="compact" end
 if not displayStyles[PBFDB.displayStyle] then PBFDB.displayStyle="classic" end
 PBFDB.barFontSize=math.max(8,math.min(24,tonumber(PBFDB.barFontSize) or 12))
 PBFDB.headerFontSize=math.max(8,math.min(24,tonumber(PBFDB.headerFontSize) or (12*(tonumber(PBFDB.groupLabelScale) or 1))))
 if not PBFDB.width then PBFDB.width=240 end
 PBFDB.scale=1 -- Overall scaling removed; normalize old saved settings.
 if not PBFDB.barScale then PBFDB.barScale=1 end
 -- Migrate the old shared opacity setting without losing user preferences.
 if PBFDB.panelOpacity==nil then PBFDB.panelOpacity=PBFDB.opacity or 1 end
 if PBFDB.barOpacity==nil then PBFDB.barOpacity=PBFDB.opacity or 1 end
 PBFDB.panelOpacity=math.max(0,math.min(1,PBFDB.panelOpacity))
 PBFDB.barOpacity=math.max(0.2,math.min(1,PBFDB.barOpacity))
 if PBFDB.titleOnHover==nil then PBFDB.titleOnHover=false end
 if PBFDB.showTitle==nil then PBFDB.showTitle=true end
 if PBFDB.locked==nil then PBFDB.locked=false end
 if PBFDB.weapons==nil then PBFDB.weapons=false end
 if PBFDB.showGroupLabels==nil then PBFDB.showGroupLabels=true end
 if not PBFDB.groupLabelScale then PBFDB.groupLabelScale=1 end
 PBFDB.groupLabelScale=math.max(0.7,math.min(2,PBFDB.groupLabelScale))
 if PBFDB.glow==nil then PBFDB.glow=true end
 if not PBFDB.positions then PBFDB.positions={} end
 if type(PBFDB.windowPositions)~="table" then PBFDB.windowPositions={} end
 if type(PBFDB.hiddenBars)~="table" then PBFDB.hiddenBars={} end
 if type(PBFDB.barOrder)~="table" then PBFDB.barOrder={} end
 if not PBFDB.known then PBFDB.known={} end
 if not PBFDB.scanned then PBFDB.scanned={} end
 if type(PBFDB.recipeSnapshots)~="table" then PBFDB.recipeSnapshots={} end
 if type(PBFAccountDB)~="table" then PBFAccountDB={} end
 if type(PBFAccountDB.recipeCatalogs)~="table" then PBFAccountDB.recipeCatalogs={} end
 -- Preserve snapshots from older per-character installations.
 for name,snapshot in pairs(PBFDB.recipeSnapshots) do
  if type(snapshot)=="table" and type(snapshot.recipes)=="table" and #snapshot.recipes>0 and not PBFAccountDB.recipeCatalogs[name] then
   local shared={}
   for _,r in ipairs(snapshot.recipes) do shared[#shared+1]={id=r.id,name=r.name,requiredSkill=r.requiredSkill} end
   PBFAccountDB.recipeCatalogs[name]={profession=name,recipes=shared,count=#shared}
  end
 end
 if PBFDB.showMinimap==nil then PBFDB.showMinimap=true end
 if PBFDB.minimapAngle==nil then PBFDB.minimapAngle=225 end
 if PBFDB.minimapHidden==nil then PBFDB.minimapHidden=(PBFDB.showMinimap==false) end
end
local function setPosition(frame,key,x,y)
 frame:ClearAllPoints()
 local p=PBFDB.positions[key]
 if p then frame:SetPoint("CENTER",UIParent,"BOTTOMLEFT",p[1],p[2])
 else frame:SetPoint("CENTER",UIParent,"CENTER",x or 0,y or 0) end
end
local function makeMovable(frame,key)
 frame:SetMovable(true); frame:EnableMouse(true); frame:RegisterForDrag("LeftButton")
 frame:SetScript("OnDragStart",function(self) if not PBFDB.locked then self.isDragging=true;self:StartMoving() end
 end)
 frame:SetScript("OnDragStop",function(self) self:StopMovingOrSizing()
  local x,y=self:GetCenter()
  if self.isDragging then self.isDragging=false;self.suppressClick=true end
  if x and y then PBFDB.positions[key]={x,y} end
 end)
end
-- Title visibility also controls the compact panel layout.  The panel remains
-- a single draggable group even when its background is fully transparent.
local titleVisible = nil
local layoutCompactBars
local function updateTitleVisibility(hovered)
 if not titleText then return end
 local show = PBFDB.showTitle and (not PBFDB.titleOnHover or hovered)
 if titleVisible == show then return end
 titleVisible = show
 if show then titleText:Show() else titleText:Hide() end
 if panel.titleAccent then panel.titleAccent:SetShown(currentDisplayStyle().accent and show or false) end
 if layoutCompactBars then layoutCompactBars() end
end
local function refreshHover()
 if not panel or not PBFDB or PBFDB.mode~="compact" then return end
 local hovered=panel:IsMouseOver()
 if not hovered then
  for _,bar in pairs(bars) do
   if bar:IsShown() and bar:IsMouseOver() then hovered=true;break end
  end
 end
 updateTitleVisibility(hovered)
end
local function createPanel()
 panel=CreateFrame("Frame","PBFMainPanel",UIParent,"BackdropTemplate")
 panel:SetWidth(260); panel:SetHeight(50)
 panel:SetBackdrop({bgFile="Interface\\Tooltips\\UI-Tooltip-Background",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",tile=true,tileSize=16,edgeSize=12,insets={left=3,right=3,top=3,bottom=3}})
 panel:SetBackdropColor(0.07,0.09,0.13,0.90)
 panel:SetFrameStrata("MEDIUM")
 setPosition(panel,"panel",0,80); makeMovable(panel,"panel")
 titleText=panel:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
 titleText:SetPoint("TOPLEFT",panel,"TOPLEFT",10,-8)
 titleText:SetText("ProfessionBars Forever")
 titleText:SetJustifyH("LEFT");titleText:SetWordWrap(false)
 titleText:SetPoint("TOPRIGHT",panel,"TOPRIGHT",-10,-8)
 panel.titleAccent=panel:CreateTexture(nil,"ARTWORK")
 panel.titleAccent:SetTexture("Interface\\Buttons\\WHITE8X8")
 panel.titleAccent:SetVertexColor(0.80,0.66,0.20,0.9)
 panel.titleAccent:SetHeight(1)
 panel.titleAccent:SetPoint("TOPLEFT",panel,"TOPLEFT",10,-26)
 panel.titleAccent:SetPoint("TOPRIGHT",panel,"TOPRIGHT",-10,-26)
 panel.titleAccent:Hide()
 panel:SetScript("OnEnter",function(self)
  refreshHover()
  GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
  GameTooltip:AddLine("ProfessionBars Forever")
  GameTooltip:AddLine(PBFDB.locked and "Positions locked" or "Drag to move",1,1,1)
  GameTooltip:AddLine("Settings: /profbar",1,1,1)
  GameTooltip:Show()
 end)
 panel:SetScript("OnLeave",function() GameTooltip:Hide();refreshHover() end)
 panel:SetScript("OnUpdate",function(self,elapsed)
  self.hoverElapsed=(self.hoverElapsed or 0)+elapsed
  if self.hoverElapsed>=0.08 then self.hoverElapsed=0;refreshHover() end
 end)
 panel:SetScript("OnMouseUp",function() end)
end
-- Weapon and Defense bars open the character Skills tab, not the professions book.
-- WoW Forever beta: clicking a character skill opens the Character pane.
-- Selecting the Skills tab automatically is a future enhancement.
local function openCharacterSkills()
 if CharacterFrame and CharacterFrame:IsShown() then return end
 if type(ToggleCharacter)=="function" then
  pcall(ToggleCharacter,"PaperDollFrame")
 end
 if CharacterFrame and not CharacterFrame:IsShown() then
  if type(ShowUIPanel)=="function" then pcall(ShowUIPanel,CharacterFrame) end
  if not CharacterFrame:IsShown() then CharacterFrame:Show() end
 end
end

-- Open the native crafting window when possible, otherwise the native professions book.
local function openNativeProfession(name)
 if name ~= "Herbalism" and name ~= "Skinning" and name ~= "Mining" and name ~= "Fishing" and not weaponNames[name] then activeCraftProfession=name end
 if (name=="Poisons" or name=="Comprehension") and C_TradeSkillUI and type(C_TradeSkillUI.OpenTradeSkill)=="function" then
  local id=skills[name] and skills[name].skillLineID
  if not id and name=="Poisons" then id=40 end
  if type(id)=="number" and id>0 then
   local success=pcall(C_TradeSkillUI.OpenTradeSkill,id)
   if success then return end
  end
 end
 local craftable = name ~= "Herbalism" and name ~= "Skinning" and name ~= "Mining" and name ~= "Fishing"
 if craftable and C_TradeSkillUI and type(C_TradeSkillUI.OpenTradeSkill)=="function" then
  local enumByName={ ["First Aid"]=0,Blacksmithing=1,Leatherworking=2,Alchemy=3,Herbalism=4,Cooking=5,Mining=6,Tailoring=7,Engineering=8,Enchanting=9,Fishing=10,Skinning=11,Jewelcrafting=12,Inscription=13 }
  local enum=enumByName[name]
  if enum and type(C_TradeSkillUI.GetProfessionSkillLineID)=="function" then
   local ok,id=pcall(C_TradeSkillUI.GetProfessionSkillLineID,enum)
   if ok and type(id)=="number" and id>0 then
    local success=pcall(C_TradeSkillUI.OpenTradeSkill,id)
    if success then return end
   end
  end
 end
 if type(ToggleProfessionsBook)=="function" then ToggleProfessionsBook();return end
 if type(ToggleProfessions)=="function" then ToggleProfessions();return end
 if type(ProfessionsFrame_LoadUI)=="function" then pcall(ProfessionsFrame_LoadUI) end
 if ProfessionsFrame and type(ProfessionsFrame.Show)=="function" then ProfessionsFrame:Show();return end
 chat("Could not open the native profession window for "..name..". Try the game's Professions shortcut.")
end
local function createBar(key)
 local f=CreateFrame("Frame",nil,UIParent,"BackdropTemplate")
 f:SetSize(240,24)
 f:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1,insets={left=1,right=1,top=1,bottom=1}})
 f:SetBackdropColor(0.055,0.065,0.075,0.95)
 f:SetBackdropBorderColor(0.55,0.47,0.32,0.95)
 f.fill=f:CreateTexture(nil,"ARTWORK")
 f.fill:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
 f.fill:SetTexCoord(0,1,0,1)
 f.fill:SetPoint("TOPLEFT",f,"TOPLEFT",2,-2)
 f.fill:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",2,2)
 f.name=f:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
 f.name:SetPoint("LEFT",f,"LEFT",7,0); f.name:SetJustifyH("LEFT")
 f.amount=f:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
 f.amount:SetPoint("RIGHT",f,"RIGHT",-7,0)
 -- Skill gain feedback stays INSIDE the corresponding bar, adjacent to its value.
 f.flash=f:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
 f.flash:SetPoint("RIGHT",f.amount,"LEFT",-9,0)
 f.flash:SetTextColor(0.45,1,0.48)
 f.flash:Hide()
 -- Gold edge flash and a moving highlight across the filled portion.
 f.gainBorder=f:CreateTexture(nil,"OVERLAY")
 f.gainBorder:SetTexture("Interface\\Buttons\\WHITE8X8")
 f.gainBorder:SetAllPoints(f)
 f.gainBorder:SetBlendMode("ADD")
 f.gainBorder:SetVertexColor(1,0.75,0.20)
 f.gainBorder:SetAlpha(0)
 f.gainShine=f:CreateTexture(nil,"OVERLAY")
 f.gainShine:SetTexture("Interface\\Buttons\\WHITE8X8")
 f.gainShine:SetBlendMode("ADD")
 f.gainShine:SetVertexColor(1,0.95,0.6)
 f.gainShine:SetWidth(20)
 f.gainShine:SetPoint("TOP",f,"TOP",0,-2)
 f.gainShine:SetPoint("BOTTOM",f,"BOTTOM",0,2)
 f.gainShine:SetAlpha(0)
 f.gainTime=0
 f.gainDuration=1.5
 f.gainFillStart=nil
 f.gainFillTarget=nil
 f:SetScript("OnUpdate",function(self,elapsed)
  if not self.gainTime or self.gainTime<=0 then return end
  self.gainTime=math.max(0,self.gainTime-elapsed)
  local progress=1-self.gainTime/self.gainDuration
  local pulse=math.sin(progress*math.pi*5)
  local fade=1-progress
  self.gainBorder:SetAlpha((0.10+0.19*math.abs(pulse))*fade)
  self:SetBackdropBorderColor(1,0.78,0.24,0.65+0.35*fade)
  self.flash:SetAlpha(math.min(1,fade*2))
  local fillWidth=self.gainFillTarget or self.fill:GetWidth()
  if self.gainFillStart and self.gainFillTarget then
   local eased=1-(1-math.min(1,progress*2))^3
   fillWidth=self.gainFillStart+(self.gainFillTarget-self.gainFillStart)*eased
   self.fill:SetWidth(math.max(1,fillWidth))
  end
  if progress<0.85 then
   local x=2+math.max(0,fillWidth-22)*(progress/0.85)
   self.gainShine:ClearAllPoints()
   self.gainShine:SetPoint("TOPLEFT",self,"TOPLEFT",x,-2)
   self.gainShine:SetPoint("BOTTOMLEFT",self,"BOTTOMLEFT",x,2)
   self.gainShine:SetAlpha(0.42*fade)
  else self.gainShine:SetAlpha(0) end
  if self.gainTime<=0 then
   self.flash:Hide()
   self.gainShine:SetAlpha(0)
   self.gainBorder:SetAlpha(0)
   self.gainFillStart=nil
   self.gainFillTarget=nil
   restoreBarBorder(self)
  end
 end)
 makeMovable(f,"bar:"..key)
 f:SetScript("OnEnter",function(self)
  if PBFDB.mode=="compact" then refreshHover() end
  GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
  GameTooltip:AddLine(key)
  addRankTooltip(key,skills[key])
  GameTooltip:AddLine((weaponNames[key] or key=="Lockpicking") and "Left-click: Open Character pane (select Skills manually)" or "Left-click: Open profession",0.85,0.9,0.7)
  if not weaponNames[key] and key~="Lockpicking" then GameTooltip:AddLine("Right-click: Recipe Finder",0.85,0.9,0.7) end
  GameTooltip:AddLine("Alt+right-click: trainer directory",0.8,0.8,0.6)
  if hasTomTom() then GameTooltip:AddLine("Alt+left-click: optional TomTom waypoint",0.8,0.8,0.6) end
  GameTooltip:Show()
 end)
 f:SetScript("OnLeave",function() GameTooltip:Hide(); if PBFDB.mode=="compact" then refreshHover() end end)
 f:SetScript("OnMouseUp",function(self,button)
  if button=="LeftButton" then if self.suppressClick then self.suppressClick=false elseif IsAltKeyDown and IsAltKeyDown() then (function() if hasTomTom() then waypointForProfession(key,skills[key]) else showTrainerDirectory(key) end end)() else if weaponNames[key] or key=="Lockpicking" then openCharacterSkills() else openNativeProfession(key) end end end
  if button=="RightButton" then
   if IsAltKeyDown and IsAltKeyDown() then showTrainerDirectory(key)
   elseif not weaponNames[key] and key~="Lockpicking" and showRecipeFinder then showRecipeFinder(key)
   end
  end
 end)
 bars[key]=f
 return f
end
local function sortedKeys(t)
 local a={}; for k in pairs(t) do table.insert(a,k) end
 table.sort(a); return a
end
-- Stable category ordering regardless of whether headings are displayed.
local secondaryProfessions={Cooking=true,["First Aid"]=true,Fishing=true,Archaeology=true,Lockpicking=true,Poisons=true,Comprehension=true}
local groupTitles={"Primary Professions","Secondary Professions","Skills"}
local groupHeaders={}
local function groupFor(name,v)
 if v.kind=="weapon" then return 3 end
 if secondaryProfessions[name] then return 2 end
 return 1
end
local function orderedVisibleSkills(includeAll)
 local grouped={{},{},{}}
 local ranks={}
 for i,name in ipairs(PBFDB.barOrder or {}) do
  if type(name)=="string" and not ranks[name] then ranks[name]=i end
 end
 for name,v in pairs(skills) do
  if includeAll or ((v.kind=="profession" or PBFDB.weapons) and not PBFDB.hiddenBars[name]) then
   local group=groupFor(name,v)
   table.insert(grouped[group],name)
  end
 end
 local result={}
 for group=1,3 do
  table.sort(grouped[group],function(a,b)
   if ranks[a] and ranks[b] then return ranks[a]<ranks[b] end
   if ranks[a] or ranks[b] then return ranks[a]~=nil end
   return a<b
  end)
  for _,name in ipairs(grouped[group]) do table.insert(result,{name=name,group=group}) end
 end
 return result
end
-- Reorder within a category, including hidden bars, without changing visibility.
local function moveSkill(name,delta)
 local entries=orderedVisibleSkills(true)
 local index
 for i,entry in ipairs(entries) do if entry.name==name then index=i;break end end
 if not index or (delta~=-1 and delta~=1) then return false end
 local target=index+delta
 if not entries[target] or entries[target].group~=entries[index].group then return false end
 entries[index],entries[target]=entries[target],entries[index]
 local order,seen={},{}
 for _,entry in ipairs(entries) do order[#order+1]=entry.name;seen[entry.name]=true end
 -- Retain preferences for temporarily unavailable skills.
 for _,saved in ipairs(PBFDB.barOrder or {}) do
  if type(saved)=="string" and not seen[saved] then order[#order+1]=saved;seen[saved]=true end
 end
 PBFDB.barOrder=order
 return true
end
local function ensureGroupHeaders()
 if groupHeaders[1] then return end
 for i=1,3 do
  local t=panel:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
  t:SetText(groupTitles[i]);t:SetTextColor(1,0.82,0)
  t:SetJustifyH("LEFT")
  groupHeaders[i]=t
 end
end
layoutCompactBars=function()
 if not panel or PBFDB.mode~="compact" then return end
 ensureGroupHeaders()
 local entries=orderedVisibleSkills()
 -- All measurements are panel-local. Overall scale is applied once by the
 -- parent frame; only the category font size uses groupLabelScale.
 local barHeight=math.max(math.floor(24*PBFDB.barScale+0.5),(PBFDB.barFontSize or 12)+4)
 local rowHeight=barHeight+7
 local y=(titleVisible and math.max(30,(PBFDB.headerFontSize or 12)+18) or 10)
 local lastGroup=nil
 for _,header in ipairs(groupHeaders) do header:Hide() end
 for _,entry in ipairs(entries) do
  if entry.group~=lastGroup then
   if PBFDB.showGroupLabels then
    local header=groupHeaders[entry.group]
    local style=currentDisplayStyle()
    header:SetText(displayText(groupTitles[entry.group],true))
    header:SetWidth(PBFDB.width-4);header:SetWordWrap(false)
    local size=PBFDB.headerFontSize or 12
    applyDisplayFont(header,size,style.headingColor)
    -- Scale only the space needed for the heading, not a second large gap.
    -- The previous 10px group gap plus 9px heading padding made small
    -- labels appear detached from their bars.
    if lastGroup then y=y+math.max(2,math.floor(size*0.15+0.5)) end
    local headingHeight=math.ceil(size*1.12)
    header:SetHeight(headingHeight)
    header:ClearAllPoints()
    header:SetPoint("TOPLEFT",panel,"TOPLEFT",10,-y)
    header:Show()
    y=y+headingHeight+math.max(2,math.floor(size*0.18+0.5))
   end
   lastGroup=entry.group
  end
  local f=bars[entry.name]
  if f then
   f:ClearAllPoints();f:SetPoint("TOPLEFT",panel,"TOPLEFT",8,-y)
  end
  y=y+rowHeight
 end
 panel:SetHeight(math.max(titleVisible and 44 or 18,y+8))
end
redraw=function()
 if not panel then return end
 local entries=orderedVisibleSkills()
 local barHeight=math.max(math.floor(24*PBFDB.barScale+0.5),(PBFDB.barFontSize or 12)+4)
 panel:SetScale(1)
 panel:SetAlpha(1)
 applyDisplayStyle()
 panel:SetWidth(PBFDB.width+16)
 local shown={}
 for i,entry in ipairs(entries) do
  local name=entry.name
  local v=skills[name]
  shown[name]=true
  local f=bars[name] or createBar(name)
  f:SetScale(1)
  f:SetAlpha(PBFDB.barOpacity)
  f:SetSize(PBFDB.width,barHeight)
  f.name:SetText(displayText(name,false))
  f.name:SetWidth(PBFDB.width*0.60);f.name:SetWordWrap(false)
  f.amount:SetWidth(PBFDB.width*0.32);f.amount:SetWordWrap(false);f.amount:SetJustifyH("RIGHT")
  f.amount:SetText(v.value.."/"..v.max)
  local c=colors[name] or (v.kind=="weapon" and {0.65,0.65,0.7}) or {0.48,0.74,0.54}
  local style=currentDisplayStyle()
  f.fill:SetTexture(style.barTexture)
  f.fill:SetTexCoord(0,1,0,1)
  local bg=style.barColor
  f:SetBackdropColor(bg[1],bg[2],bg[3],bg[4])
  if not f.gainTime or f.gainTime<=0 then restoreBarBorder(f) end
  applyDisplayFont(f.name,PBFDB.barFontSize or 12,{0.95,0.95,0.92})
  applyDisplayFont(f.amount,PBFDB.barFontSize or 12,{0.95,0.95,0.92})
  c=displayBarColor(c)
  f.fill:SetVertexColor(c[1],c[2],c[3])
  applyProfessionTexture(f.fill,name)
  local targetWidth=math.max(1,(PBFDB.width-4)*math.min(1,v.value/math.max(1,v.max)))
  if f.gainTime and f.gainTime>0 and f.gainFillStart then f.gainFillTarget=targetWidth else f.fill:SetWidth(targetWidth) end
  f:SetParent(UIParent);f:EnableMouse(true)
  if PBFDB.mode=="compact" then
   f:SetFrameStrata(panel:GetFrameStrata())
   f:SetFrameLevel(panel:GetFrameLevel()+3)
  else
   setPosition(f,"bar:"..name,-120,100-(i-1)*42)
  end
  f:Show()
 end
 for name,f in pairs(bars) do if not shown[name] then f:Hide() end end
 if PBFDB.mode=="compact" then
  panel:Show()
  layoutCompactBars()
 else
  panel:Hide()
  for _,header in ipairs(groupHeaders) do header:Hide() end
 end
 titleText:SetText(displayText(currentDisplayStyle().uppercase and "Professions" or "ProfessionBars Forever",true))
 refreshHover()
end
-- Forever 1.60.1 uses modern profession APIs. Prefer the player's actual
-- learned professions via GetProfessions; never show unlearned skill lines.
local scanSource="none"
local function collectProfessions()
 local found={}
 -- Class skills are not necessarily included in GetProfessions' six slots.
 local classNames={Lockpicking=true,Poisons=true,Comprehension=true}
 local function readClassSkills(countFn,infoFn)
  if type(countFn)~="function" or type(infoFn)~="function" then return end
  local ok,n=pcall(countFn)
  if not ok or type(n)~="number" then return end
  for i=1,n do
   local good,a,b,c,d,e,f,g,h=pcall(infoFn,i)
   if good then
    local name,header,rank,cap
    if type(a)=="table" then
     name=a.skillName or a.name;header=a.isHeader
     rank=a.skillLevel or a.rank;cap=a.maxSkillLevel or a.maxRank
    else name=a;header=b;rank=d;cap=g end
    if classNames[name] and not header and type(rank)=="number" and rank>=0 and type(cap)=="number" and cap>0 then
     found[name]={value=rank,max=cap,kind="profession",skillLineID=type(a)=="table" and a.skillID or nil}
    end
   end
  end
 end
 local function supplement()
  if C_SkillInfo then
   -- Direct lookup also works when the skill's UI header is collapsed.
   if type(C_SkillInfo.GetSkillLineInfoByID)=="function" then
    for name,id in pairs({Lockpicking=633,Poisons=40}) do
     local ok,info=pcall(C_SkillInfo.GetSkillLineInfoByID,id)
     if ok and type(info)=="table" and not info.isHeader then
      local rank,cap=info.rank or info.skillLevel,info.maxRank or info.maxSkillLevel
      if type(rank)=="number" and rank>=0 and type(cap)=="number" and cap>0 then
       found[name]={value=rank,max=cap,kind="profession",skillLineID=id}
      end
     end
    end
   end
   readClassSkills(C_SkillInfo.GetNumSkillLines,C_SkillInfo.GetSkillLineInfo)
  end
  readClassSkills(GetNumSkillLines,GetSkillLineInfo)
 end
 local function add(name,rank,cap,skillLineID)
  if type(name)=="string" and professions[name] and type(rank)=="number" and type(cap)=="number" and cap>0 and rank>=0 then
   found[name]={value=rank,max=cap,kind="profession",skillLineID=skillLineID}
  end
 end
 if type(GetProfessions)=="function" and type(GetProfessionInfo)=="function" then
  local function pack(...) return {n=select("#",...),...} end
  local indices=pack(pcall(GetProfessions))
  if indices[1] then
   for slot=2,indices.n do
    local index=indices[slot]
    if type(index)=="number" then
     local valid,name,icon,rank,cap,numSpells,spellOffset,skillLineID=pcall(GetProfessionInfo,index)
     if valid then add(name,rank,cap,skillLineID) end
    end
   end
  end
 end
 if next(found) then supplement();return found,"GetProfessions/GetProfessionInfo" end
 -- Backup: scan modern skill lines explicitly associated with learned professions.
 if C_TradeSkillUI and type(C_TradeSkillUI.GetAllProfessionTradeSkillLines)=="function"
  and type(C_TradeSkillUI.GetProfessionInfoBySkillLineID)=="function" then
  local ok,ids=pcall(C_TradeSkillUI.GetAllProfessionTradeSkillLines)
  if ok and type(ids)=="table" then
   for _,id in ipairs(ids) do
    local valid,info=pcall(C_TradeSkillUI.GetProfessionInfoBySkillLineID,id)
    if valid and type(info)=="table" then
     add(info.professionName or info.parentProfessionName,info.skillLevel,info.maxSkillLevel,id)
    end
   end
  end
 end
 if next(found) then supplement();return found,"C_TradeSkillUI.GetAllProfessionTradeSkillLines" end
 -- Last fallback for classic-compatible skill lists.
 if type(GetNumSkillLines)=="function" and type(GetSkillLineInfo)=="function" then
  local ok,n=pcall(GetNumSkillLines)
  if ok and type(n)=="number" then
   for i=1,n do
    local valid,name,isHeader,_,rank,_,_,cap=pcall(GetSkillLineInfo,i)
    if valid and not isHeader then add(name,rank,cap) end
   end
  end
 end
 supplement()
 return found,next(found) and "GetSkillLineInfo" or "none"
end
local function scanSkills(initial)
 local new,source=collectProfessions()
 scanSource=source
 if PBFDB.weapons then
  local function readSkillLine(countFn,infoFn)
   if type(countFn)~="function" or type(infoFn)~="function" then return end
   local ok,n=pcall(countFn)
   if not ok or type(n)~="number" then return end
   for i=1,n do
    local valid,a,b,c,d,e,f,g,h=pcall(infoFn,i)
    if valid then
     local name,header,rank,cap
     if type(a)=="table" then
      name=a.skillName or a.name
      header=a.isHeader
      rank=a.skillLevel or a.rank
      cap=a.maxSkillLevel or a.maxRank
     else
      name=a;header=b;rank=d;cap=h
     end
     if type(name)=="string" and weaponNames[name] and not header and type(rank)=="number" and type(cap)=="number" and cap>0 then
      new[name]={value=rank,max=cap,kind="weapon"}
     end
    end
   end
  end
  if C_SkillInfo then readSkillLine(C_SkillInfo.GetNumSkillLines,C_SkillInfo.GetSkillLineInfo) end
  readSkillLine(GetNumSkillLines,GetSkillLineInfo)
 end
 for name,v in pairs(new) do
  local old=lastValues[name]
  if not initial and old and v.value>old then
   if PBFDB.glow then
    local f=bars[name] or createBar(name)
    f.flash:SetText("+"..(v.value-old))
    f.flash:SetAlpha(1)
    f.flash:Show()
    f.gainDuration=1.5
    f.gainTime=f.gainDuration
    f.gainFillStart=math.max(1,(PBFDB.width-4)*math.min(1,old/math.max(1,v.max)))
    f.gainFillTarget=math.max(1,(PBFDB.width-4)*math.min(1,v.value/math.max(1,v.max)))
    f.fill:SetWidth(f.gainFillStart)
   end
  end
  lastValues[name]=v.value
 end
 skills=new
 if PBFCharacterStore then PBFCharacterStore:RecordSkills(new,source) end
 redraw()
end
-- Capture learned recipes from the modern profession UI (and older clients).
-- Recipe IDs are retained as keys where possible, so duplicate names do not collide.
local recipeScanSource="none"
local function currentCraftName()
 -- GetTradeSkillLine is nil on Forever 1.60.1; the name of the last
 -- profession opened through a PBF bar is the most reliable hint.
 local t=C_TradeSkillUI
 if t and type(t.GetTradeSkillLine)=="function" then
  local ok,id=pcall(t.GetTradeSkillLine)
  if ok and type(id)=="number" and type(t.GetProfessionInfoBySkillLineID)=="function" then
   local good,info=pcall(t.GetProfessionInfoBySkillLineID,id)
   if good and type(info)=="table" then
    local n=info.professionName or info.parentProfessionName
    if professions[n] then return n end
   end
  end
 end
 if type(GetTradeSkillLine)=="function" then
  local ok,n=pcall(GetTradeSkillLine)
  if ok and type(n)=="string" and professions[n] then return n end
 end
 if activeCraftProfession then return activeCraftProfession end
 -- Some Forever builds expose a profession ID but not its name.
 -- Avoid attributing a scan to a guessed profession.
 return nil
end
-- The recipe API varies by client build. Only display a skill requirement
-- when the client actually supplies one; never infer it from recipe ID.
local function recipeRequiredSkill(info,id,modern)
 local function getNumber(data)
  if type(data)~="table" then return nil end
  for _,key in ipairs({"requiredSkillLevel","requiredSkill","requiredSkillRank","minSkillLevel","skillLevelRequired"}) do
   local value=data[key]
   if type(value)=="number" and value>0 then return math.floor(value) end
  end
  return nil
 end
 local value=getNumber(info)
 if value then return value end
 if modern and type(modern.GetRecipeSchematic)=="function" then
  local ok,schematic=pcall(modern.GetRecipeSchematic,id,false)
  if ok then return getNumber(schematic) end
 end
 return nil
end
-- Store recipe catalogs account-wide and learned flags per character. Never replace
-- an existing catalog with an empty or incomplete API response.
local function persistRecipes(profession,list)
 if not professions[profession] or type(list)~="table" or #list==0 then return false end
 local filtered={}
 for _,r in ipairs(list) do
  if PBFCharacterStore:BelongsToProfession(profession,r.id) then filtered[#filtered+1]=r end
 end
 list=filtered
 if #list==0 then return false end
 local existing=PBFAccountDB.recipeCatalogs[profession]
 local merged={}
 if existing and type(existing.recipes)=="table" then
  for _,r in ipairs(existing.recipes) do if type(r.id)=="number" and PBFCharacterStore:BelongsToProfession(profession,r.id) then merged[r.id]={id=r.id,name=r.name,requiredSkill=r.requiredSkill} end end
 end
 -- Learned flags are merged per recipe ID (true/false). IDs the API did not report
 -- keep their previous value, so a partial load never turns known recipes into missing ones.
 PBFDB.recipeKnownByID=PBFDB.recipeKnownByID or {}
 local flags=PBFDB.recipeKnownByID[profession] or {}
 for _,r in ipairs(list) do
  if type(r.id)=="number" and type(r.name)=="string" then
   local old=merged[r.id] or {}
   merged[r.id]={id=r.id,name=r.name,requiredSkill=r.requiredSkill or old.requiredSkill}
   if type(r.learned)=="boolean" and (r.learned or flags[r.id]~=true) then flags[r.id]=r.learned end
  end
 end
 PBFDB.recipeKnownByID[profession]=flags
 if PBFCharacterStore then PBFCharacterStore:MergeRecipes(profession,list) end
 local catalog={}
 for _,r in pairs(merged) do catalog[#catalog+1]=r end
 table.sort(catalog,function(a,b) return (a.name or "")<(b.name or "") end)
 PBFAccountDB.recipeCatalogs[profession]={profession=profession,recipes=catalog,count=#catalog}
 return true
end
-- Seed only verified data. Other professions remain visible without inventing recipe lists.
local function seedVerifiedCatalogs()
 if not PBFAccountDB or not PBFAccountDB.recipeCatalogs then return end
 local old=PBFAccountDB.recipeCatalogs.Cooking
 if (not old or not old.recipes or #old.recipes<132) and type(PBFSeedCooking)=="table" then
  local list={}
  for _,r in ipairs(PBFSeedCooking) do list[#list+1]={id=r[1],name=r[2]} end
  PBFAccountDB.recipeCatalogs.Cooking={profession="Cooking",recipes=list,count=#list,seeded=true}
 end
end
-- Bundled client catalog rows for a profession (unverified candidates), or nil.
local function clientCatalogRows(profession)
 local db=PBFClientCatalog70862
 return db and type(db.professions)=="table" and db.professions[profession] or nil
end
-- Imported fallback names may start with an output item ID ("13447: Elixir ...").
local function catalogDisplayName(s)
 return (tostring(s or ""):gsub("^%d+:%s*",""))
end
-- Build the Recipe Finder list: recipes scanned from this client (account-wide names)
-- merged with the bundled client catalog, keyed by spell ID. Learned status comes only
-- from this character's own profession scans; catalog data never marks anything learned.
local function loadSavedRecipeSnapshot(profession)
 if not profession then return false end
 local shared=PBFAccountDB and PBFAccountDB.recipeCatalogs and PBFAccountDB.recipeCatalogs[profession]
 local old=viewingCurrentCharacter() and PBFDB and PBFDB.recipeSnapshots and PBFDB.recipeSnapshots[profession]
 local snapshot=shared or old
 local profile=viewedProfile()
 local known=profile and profile.knownByID[profession]
 local list,index={},{}
 if type(snapshot)=="table" and type(snapshot.recipes)=="table" then
  for _,r in ipairs(snapshot.recipes) do
   if type(r.id)=="number" and type(r.name)=="string" and not index[r.id] and PBFCharacterStore:BelongsToProfession(profession,r.id) then
    local meta=recipeMetadata(r.id,r.name)
    local entry={id=r.id,name=r.name,requiredSkill=r.requiredSkill or meta.requiredSkill,source=meta.source,sourceDetails=meta.details,sourceLocation=meta.location}
    index[r.id]=entry;list[#list+1]=entry
   end
  end
 end
 local clientRows=clientCatalogRows(profession)
 if clientRows then
  for _,c in ipairs(clientRows) do
   local id=c[1]
   if type(id)=="number" then
    local entry=index[id]
    if not entry then
     local name=catalogDisplayName(c[4])
     local meta=recipeMetadata(id,name)
     entry={id=id,name=name,requiredSkill=meta.requiredSkill,source=meta.source,sourceDetails=meta.details,sourceLocation=meta.location,catalogOnly=true}
     index[id]=entry;list[#list+1]=entry
    end
    -- Some spell IDs appear twice in the catalog; the first record wins.
    if not entry.client then
     entry.client={kind=c[3],nameEvidence=c[5],outputs=c[6],low=c[7],high=c[8],raw=c[9],associated=c[10]}
    end
   end
  end
 end
 if #list==0 then return false end
 local legacy
 if not known and old and type(old.recipes)=="table" then
  legacy={}
  for _,prior in ipairs(old.recipes) do if type(prior.id)=="number" and type(prior.learned)=="boolean" then legacy[prior.id]=prior.learned end end
 end
 for _,entry in ipairs(list) do
  if known then
   local v=known[entry.id]
   if v~=nil then entry.learned=(v==true) else entry.unseen=true end
  elseif legacy then
   entry.learned=legacy[entry.id]
  end
 end
 table.sort(list,function(a,b)
  local na,nb=string.lower(a.name),string.lower(b.name)
  if na~=nb then return na<nb end
  return a.id<b.id
 end)
 liveRecipes={profession=profession,list=list,fromSnapshot=true,characterKey=viewedCharacterKey or PBFCharacterStore.currentKey}
 return true
end
local function captureRecipeSnapshot()
 if not viewingCurrentCharacter() then chat("Viewing a saved alt; open a profession on the logged-in character to scan it.");return end
 if liveRecipes.profession and liveRecipes.list then
  -- Never persist unverified catalog candidates as if they were scanned recipes.
  local scanned={}
  for _,r in ipairs(liveRecipes.list) do if not r.catalogOnly then scanned[#scanned+1]=r end end
  if persistRecipes(liveRecipes.profession,scanned) then
   chat("Saved "..#scanned.." recipes for "..liveRecipes.profession.." (automatic on profession open).");return
  end
 end
 chat("No identifiable profession data available to save yet.")
end
local function loadFirstSavedProfession()
 if not PBFAccountDB or not PBFAccountDB.recipeCatalogs then return false end
 local names={}
 for name,data in pairs(PBFAccountDB.recipeCatalogs) do if data.recipes and #data.recipes>0 then names[#names+1]=name end end
 table.sort(names)
 if #names==0 then return false end
 return loadSavedRecipeSnapshot(names[1])
end
local function scanRecipes()
 if not PBFDB then return end
 -- Closing the profession UI can leave recipe IDs cached but learned flags empty/false.
 local open=(ProfessionsFrame and ProfessionsFrame:IsShown())
  or (TradeSkillFrame and TradeSkillFrame:IsShown()) or (CraftFrame and CraftFrame:IsShown())
 if not open then return end
 local modern=C_TradeSkillUI
 if not modern or type(modern.GetAllRecipeIDs)~="function" or type(modern.GetRecipeInfo)~="function" then return end
 for _,method in ipairs({"IsTradeSkillLinked","IsTradeSkillGuild","IsNPCCrafting"}) do
  if type(modern[method])=="function" then
   local ok,remote=pcall(modern[method]);if ok and remote then return end
  end
 end
 local ok,ids=pcall(modern.GetAllRecipeIDs)
 if not ok or type(ids)~="table" or #ids==0 then return end
 -- Forever may expose multiple professions in one GetAllRecipeIDs response.
 -- Route each spell independently; never label an entire response from the selected tab.
 local list={}
 local displayOrder=PBFRecipeLayout and PBFRecipeLayout:CaptureOrder() or {}
 local found,missing=0,0
 for _,id in ipairs(ids) do
  local good,info=pcall(modern.GetRecipeInfo,id)
  if good and type(info)=="table" and type(info.name)=="string" and info.name~="" then
   if PBFRecipeLayout then
    PBFRecipeLayout:Capture(id,info,PBFCharacterStore:RecipeOwners(id),displayOrder[id])
   end
   local learned
   if type(info.learned)=="boolean" then learned=info.learned end
   list[#list+1]={id=id,name=info.name,learned=learned,requiredSkill=recipeRequiredSkill(info,id,modern)}
   if learned==true then found=found+1 elseif learned==false then missing=missing+1 end
  end
 end
 if #list==0 then return end
 local groups,unknown=PBFCharacterStore:PartitionRecipes(list)
 for profession,rows in pairs(groups) do
  persistRecipes(profession,rows)
  PBFDB.scanned[profession]=true
 end
 -- Preserve unclassified observations without putting them in the selected profession.
 PBFAccountDB.unassignedRecipeRows=PBFAccountDB.unassignedRecipeRows or {}
 local profile=PBFCharacterStore:Get()
 profile.unassignedKnownByID=profile.unassignedKnownByID or {}
 for _,r in ipairs(unknown) do
  PBFAccountDB.unassignedRecipeRows[r.id]={id=r.id,name=r.name,requiredSkill=r.requiredSkill}
  if type(r.learned)=="boolean" and (r.learned or profile.unassignedKnownByID[r.id]~=true) then
   profile.unassignedKnownByID[r.id]=r.learned
  end
 end
 -- Preserve the selected profession and selected character during a mixed scan.
 if liveRecipes.profession then loadSavedRecipeSnapshot(liveRecipes.profession) end
 recipeScanSource="C_TradeSkillUI ("..found.." learned, "..missing.." unlearned; per-spell profession routing)"
 if browser and browser:IsShown() then browser.refresh() end
end
local knownScanPending=false
local function queueKnownSpellScan()
 if knownScanPending then return end
 knownScanPending=true
 local function run()
  knownScanPending=false
  if not PBFCharacterStore or not PBFCharacterStore:Get() then return end
  PBFCharacterStore:ScanKnownSpells(PBFClientCatalog70862)
  if liveRecipes.profession then loadSavedRecipeSnapshot(liveRecipes.profession) end
  if browser and browser:IsShown() then browser.refresh() end
 end
 if C_Timer and C_Timer.After then C_Timer.After(0.5,run) else run() end
end
local function makeButton(parent,label,x,y,w,callback)
 local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
 b:SetWidth(w); b:SetHeight(23); b:SetPoint("TOPLEFT",parent,"TOPLEFT",x,y)
 b:SetText(label); b:SetScript("OnClick",callback)
 return b
end
-- Upgrade summary for the Recipe Finder: next rank, skill needed, how to get it, and a
-- trainer. Uses the same rank guide and trainer directory as the bar tooltips; Classic
-- references stay labeled as such.
local function upgradeSummary(name)
 if not viewingCurrentCharacter() then
  local p=viewedProfile();local v=viewedSkills()[name]
  return "Saved character: "..(p and p.name or "?").." | "..name..(v and (" "..v.value.." / "..v.max) or " not recorded").." | Log into this character to update."
 end
 local guides=rankGuides[name]
 if not guides then return "Upgrades: guide not verified for Forever." end
 local skill=skills[name]
 local rank,targetCap
 local lines={}
 if not skill then
  targetCap=75
  lines[1]="Not learned: visit a "..name.." trainer to learn it."
 else
  local capNow=tonumber(skill.max) or 0
  local current=tonumber(skill.value) or 0
  for _,g in ipairs(guides) do if capNow<=g.cap then rank=g;break end end
  if not rank then return "Upgrades: no further rank listed ("..current.."/"..capNow..")." end
  targetCap=rank.nextCap
  local need=math.max(0,rank.required-current)
  lines[1]="Next: "..rank.rank.." ("..rank.nextCap.." cap) - "..(need>0 and ("needs skill "..rank.required.." ("..need.." to go)") or "skill requirement met").." - "..rank.method
 end
 local matches=orderedTrainers(name,targetCap)
 if #matches>0 then
  local e=matches[1].entry
  local coords=(type(e.x)=="number" and type(e.y)=="number") and string.format(" (%.1f, %.1f)",e.x,e.y) or ""
  local tag=matches[1].distance and " [same zone]" or ""
  local classic=(e.confidence~="Forever documented") and " - Classic ref, unconfirmed" or ""
  lines[#lines+1]="Trainer: "..(e.npc or "?").." - "..(e.zone or "?")..coords..tag..classic..(#matches>1 and ("  (+"..(#matches-1).." more)") or "")
 elseif rank then
  lines[#lines+1]=rank.detail
 else
  lines[#lines+1]="No trainer locations bundled for this profession yet."
 end
 return table.concat(lines,"\n")
end
local function createBrowser()
 browser=CreateFrame("Frame","PBFRecipeBrowser",UIParent,"BackdropTemplate")
 browser:SetSize(860,570)
 browser:SetFrameStrata("DIALOG")
 browser:SetBackdrop({bgFile="Interface\\DialogFrame\\UI-DialogBox-Background",edgeFile="Interface\\DialogFrame\\UI-DialogBox-Border",tile=true,tileSize=32,edgeSize=28,insets={left=12,right=12,top=12,bottom=12}})
 browser:SetBackdropColor(0.055,0.045,0.035,1)
 -- Dialog background artwork is translucent even with backdrop alpha set to 1.
 -- Add a genuinely opaque fill behind the content while preserving the WoW border.
 local solidBackground=browser:CreateTexture(nil,"BACKGROUND",nil,1)
 solidBackground:SetTexture("Interface\\Buttons\\WHITE8X8")
 solidBackground:SetPoint("TOPLEFT",browser,"TOPLEFT",14,-14)
 solidBackground:SetPoint("BOTTOMRIGHT",browser,"BOTTOMRIGHT",-14,14)
 solidBackground:SetVertexColor(0.065,0.052,0.044,1)
 browser.solidBackground=solidBackground
 browser:EnableMouse(true);browser:SetMovable(true);browser:RegisterForDrag("LeftButton")
 setupFloatingWindow(browser,"recipeBrowser",-170,-35)
 local function label(text,x,y,w,font)
  local f=browser:CreateFontString(nil,"OVERLAY",font or "GameFontHighlightSmall")
  f:SetPoint("TOPLEFT",browser,"TOPLEFT",x,y);f:SetWidth(w);f:SetJustifyH("LEFT");f:SetText(text);return f
 end
 local heading=browser:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
 heading:SetPoint("TOP",browser,"TOP",0,-20);heading:SetText("Recipe Finder")
 makeButton(browser,"X",811,-13,25,function() browser:Hide() end)
 local hint=label("Saved per character. Known recipes update automatically where supported. Hover a recipe to see which characters know it.",28,-48,540)
 hint:SetTextColor(0.78,0.75,0.69)
 browser.status=label("",28,-88,790,"GameFontNormal")
 if type(PBFCreateCatalogButton)=="function" then PBFCreateCatalogButton(browser) end
 if browser.PBFCatalogButton then
  browser.PBFCatalogButton:ClearAllPoints()
  browser.PBFCatalogButton:SetSize(155,23)
  browser.PBFCatalogButton:SetText("Client Catalog")
  browser.PBFCatalogButton:SetPoint("TOPRIGHT",browser,"TOPRIGHT",-76,-20)
 end
 local characterDropdown=CreateFrame("Frame","PBFCharacterDropdown",browser,"UIDropDownMenuTemplate")
 characterDropdown:SetPoint("TOPLEFT",browser,"TOPLEFT",580,-51)
 UIDropDownMenu_SetWidth(characterDropdown,205)
 UIDropDownMenu_Initialize(characterDropdown,function(self,level)
  for _,row in ipairs(PBFCharacterStore:List()) do
   local key,p=row.key,row.profile
   local info=UIDropDownMenu_CreateInfo()
   info.text=p.name..(key==PBFCharacterStore.currentKey and " (you)" or "")
   info.checked=(key==(viewedCharacterKey or PBFCharacterStore.currentKey))
   info.func=function()
    viewedCharacterKey=key
    local saved=liveRecipes.profession
    local known={}
    for name in pairs(p.skills or {}) do known[#known+1]=name end
    table.sort(known)
    if not saved or not p.skills[saved] then saved=known[1] or saved or "Cooking" end
    browser.selectProfession(saved);CloseDropDownMenus()
   end
   UIDropDownMenu_AddButton(info,level)
  end
 end)

 -- Standard WoW dropdown: known professions first, then unlearned professions.
 local professionDropdown=CreateFrame("Frame","PBFProfessionDropdown",browser,"UIDropDownMenuTemplate")
 professionDropdown:SetPoint("TOPLEFT",browser,"TOPLEFT",8,-103)
 UIDropDownMenu_SetWidth(professionDropdown,195)
 local function selectProfession(name)
  if not loadSavedRecipeSnapshot(name) then
   liveRecipes={profession=name,list={},fromSnapshot=false,catalogUnavailable=true}
  end
  PBFRecipeLayout:RefreshProfession(name,liveRecipes.list)
  PBFDB.selectedCollection=name
  browser.page=1;browser.scrollOffset=0;browser.selectedID=nil;browser.collapsed={};browser.refresh()
 end
 browser.selectProfession=selectProfession
 UIDropDownMenu_Initialize(professionDropdown,function(self,level)
  local known,unknown={},{}
  for name in pairs(professions) do
   if viewedSkills()[name] then known[#known+1]=name else unknown[#unknown+1]=name end
  end
  table.sort(known);table.sort(unknown)
  local function addHeading(text)
   local info=UIDropDownMenu_CreateInfo();info.text=text;info.isTitle=true;info.notCheckable=true
   UIDropDownMenu_AddButton(info,level)
  end
  local function addOption(name)
   local info=UIDropDownMenu_CreateInfo()
   local cat=PBFAccountDB and PBFAccountDB.recipeCatalogs and PBFAccountDB.recipeCatalogs[name]
   local n=cat and cat.recipes and #cat.recipes or 0
   local clientRows=clientCatalogRows(name)
   if clientRows and #clientRows>n then n=#clientRows end
   info.text=name..(gatheringProfessions[name] and (n>0 and (" (gathering + "..n.." crafts)") or " (gathering)") or (n>0 and (" ("..n.." recipes)") or " (catalog pending)"))
   info.checked=(liveRecipes.profession==name)
   info.func=function() selectProfession(name);CloseDropDownMenus() end
   UIDropDownMenu_AddButton(info,level)
  end
  addHeading("Known Professions")
  for _,name in ipairs(known) do addOption(name) end
  addHeading("Unlearned Professions")
  for _,name in ipairs(unknown) do addOption(name) end
 end)
 label("Search",253,-117,53,"GameFontNormalSmall")
 local search=CreateFrame("EditBox",nil,browser,"InputBoxTemplate")
 search:SetSize(240,22);search:SetPoint("TOPLEFT",browser,"TOPLEFT",307,-111)
 search:SetAutoFocus(false);search:SetMaxLetters(80)
 search:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
 browser.searchBox=search;browser.filter="all";browser.sourceFilter="all";browser.page=1
 local filter=makeButton(browser,"Status: All",563,-110,132,function()
  local options={"all","known","missing","learnable"};local i=1
  for n,v in ipairs(options) do if v==browser.filter then i=n;break end end
  browser.filter=options[i%#options+1];browser.page=1;browser.scrollOffset=0;browser.refresh()
 end)
 local sourceButton=makeButton(browser,"Source: All",702,-110,132,function()
  local options={"all","trainer","vendor","world drop","quest","other","unknown"};local i=1
  for n,v in ipairs(options) do if v==browser.sourceFilter then i=n;break end end
  browser.sourceFilter=options[i%#options+1];browser.page=1;browser.scrollOffset=0;browser.refresh()
 end)
 local count=label("",29,-145,270,"GameFontNormalSmall")
 browser.grouped=PBFDB.recipeGrouped~=false
 browser.collapsed={}
 local groupButton=makeButton(browser,browser.grouped and "View: WoW Groups" or "View: Flat",310,-142,150,function()
  browser.grouped=not browser.grouped;PBFDB.recipeGrouped=browser.grouped
  browser.scrollOffset=0;browser.refresh()
 end)
 -- Click headers to sort; Shift-click adds or changes a secondary key.
 -- Third click removes that key and returns to the default sort.
 local sortColumns={
  {key="name",title="Recipe",x=28,w=206},
  {key="status",title="Status",x=238,w=68},
  {key="skill",title="Skill",x=310,w=36},
  {key="learnLevel",title="Learn\nLvl",x=347,w=49},
  {key="useLevel",title="Use\nLvl",x=399,w=48},
 }
 local sortButtons={}
 local function getSortSpec()
  if type(PBFDB.recipeSort)~="table" then PBFDB.recipeSort={} end
  return PBFDB.recipeSort
 end
 local function sortClick(key)
  browser.grouped=false;PBFDB.recipeGrouped=false
  local spec=getSortSpec()
  local shift=type(IsShiftKeyDown)=="function" and IsShiftKeyDown()
  local idx
  for i,entry in ipairs(spec) do if entry.key==key then idx=i;break end end
  local nextDirection=idx and (spec[idx].dir=="asc" and "desc" or nil) or "asc"
  if not shift then
   -- A plain click changes the primary sort, preserving no secondary keys.
   PBFDB.recipeSort=nextDirection and {{key=key,dir=nextDirection}} or {}
  else
   if idx then table.remove(spec,idx) end
   if nextDirection then spec[#spec+1]={key=key,dir=nextDirection} end
  end
  browser.page=1;browser.scrollOffset=0;browser.refresh()
 end
 for _,col in ipairs(sortColumns) do
  local b=CreateFrame("Button",nil,browser)
  b:SetPoint("TOPLEFT",browser,"TOPLEFT",col.x,-170)
  b:SetSize(col.w,23)
  local t=b:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
  if col.key=="skill" or col.key=="learnLevel" or col.key=="useLevel" then
   t:SetPoint("CENTER",b,"CENTER",0,0);t:SetJustifyH("CENTER");t:SetWidth(col.w)
  else t:SetPoint("LEFT",b,"LEFT",3,0);t:SetJustifyH("LEFT");t:SetWidth(col.w-5) end
  b.label=t;b.title=col.title;b.sortKey=col.key
  b:SetScript("OnClick",function() sortClick(col.key) end)
  b:SetScript("OnEnter",function(self)
   self.label:SetTextColor(1,1,1)
   if self.sortKey=="learnLevel" then
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip:AddLine("Level required to learn")
    GameTooltip:AddLine("Minimum character level reported by the spell API. ? means not reported.",1,1,1,true)
    GameTooltip:Show()
   elseif self.sortKey=="useLevel" then
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip:AddLine("Level required to use")
    GameTooltip:AddLine("Minimum character level to use the crafted item. None means no level requirement; ? means not reported. Varies means outputs have different requirements; see details.",1,1,1,true)
    GameTooltip:Show()
   end
  end)
  b:SetScript("OnLeave",function(self) self.label:SetTextColor(1,0.82,0);GameTooltip:Hide() end)
  sortButtons[#sortButtons+1]=b
 end
 local detailsBg=CreateFrame("Frame",nil,browser,"BackdropTemplate")
 detailsBg:SetPoint("TOPLEFT",browser,"TOPLEFT",480,-171);detailsBg:SetSize(350,323)
 detailsBg:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=12,insets={left=4,right=4,top=4,bottom=4}})
 detailsBg:SetBackdropColor(0.10,0.085,0.065,0.97)
 detailsBg:SetBackdropBorderColor(0.38,0.29,0.17,0.9)
 -- Source-related fields are shown in the details panel rather than table
 -- columns. Provide compact sort controls for those fields as well.
 local extraSortColumns={
  {key="source",title="Source",x=493,w=91},
  {key="details",title="NPC / Mob",x=588,w=111},
  {key="location",title="Location",x=703,w=112},
 }
 for _,col in ipairs(extraSortColumns) do
  local b=CreateFrame("Button",nil,browser)
  b:SetPoint("TOPLEFT",browser,"TOPLEFT",col.x,-150)
  b:SetSize(col.w,19)
  local t=b:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
  t:SetPoint("LEFT",b,"LEFT",2,0);t:SetWidth(col.w-3);t:SetJustifyH("LEFT")
  b.label=t;b.title=col.title;b.sortKey=col.key
  b:SetScript("OnClick",function() sortClick(col.key) end)
  b:SetScript("OnEnter",function(self) self.label:SetTextColor(1,1,1) end)
  b:SetScript("OnLeave",function(self) self.label:SetTextColor(1,0.82,0) end)
  sortButtons[#sortButtons+1]=b
 end
 local detailsScroll=CreateFrame("ScrollFrame",nil,detailsBg,"UIPanelScrollFrameTemplate")
 detailsScroll:SetPoint("TOPLEFT",detailsBg,"TOPLEFT",12,-12)
 detailsScroll:SetPoint("BOTTOMRIGHT",detailsBg,"BOTTOMRIGHT",-30,12)
 local detailsContent=CreateFrame("Frame",nil,detailsScroll)
 detailsContent:SetSize(302,300)
 detailsScroll:SetScrollChild(detailsContent)
 local details=detailsContent:CreateFontString(nil,"OVERLAY","GameFontHighlight")
 details:SetPoint("TOPLEFT",detailsContent,"TOPLEFT",4,-6)
 details:SetWidth(294);details:SetJustifyH("LEFT");details:SetJustifyV("TOP")
 local function setDetailsText(text)
  details:SetText(text)
  detailsContent:SetHeight(math.max(299,details:GetStringHeight()+20))
 end
 detailsScroll:EnableMouseWheel(true)
 detailsScroll:SetScript("OnMouseWheel",function(self,delta)
  self:SetVerticalScroll(math.max(0,math.min(self:GetVerticalScrollRange(),self:GetVerticalScroll()-delta*35)))
 end)
 setDetailsText("Select a recipe to see its details.")
 local rowButtons={}
 for i=1,14 do
  local btn=CreateFrame("Button",nil,browser)
  btn:SetSize(414,21);btn:SetPoint("TOPLEFT",browser,"TOPLEFT",28,-196-(i-1)*21)
  local selection=btn:CreateTexture(nil,"BACKGROUND",nil,-1)
  selection:SetAllPoints();selection:SetTexture("Interface\\Buttons\\WHITE8X8");selection:SetVertexColor(0.75,0.52,0.12,0.32);selection:Hide()
  btn.selection=selection
  local highlight=btn:CreateTexture(nil,"BACKGROUND")
  highlight:SetAllPoints();highlight:SetTexture("Interface\\Buttons\\WHITE8X8");highlight:SetVertexColor(0.55,0.40,0.17,0.25);highlight:Hide()
  btn:SetScript("OnEnter",function(self)
   highlight:Show()
   if not self.recipeID then return end
   local names=PBFCharacterStore:KnownOn(liveRecipes.profession,self.recipeID)
   GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
   GameTooltip:AddLine("Known on saved characters")
   if #names==0 then GameTooltip:AddLine("No saved character has confirmed this recipe.",1,1,1,true) end
   for i=1,math.min(10,#names) do GameTooltip:AddLine(names[i],0.6,1,0.7) end
   if #names>10 then GameTooltip:AddLine("+"..(#names-10).." more") end
   GameTooltip:Show()
  end)
  btn:SetScript("OnLeave",function() highlight:Hide();GameTooltip:Hide() end)
  local cells={}
  for j,c in ipairs({{0,206},{210,68},{282,36},{319,49},{371,48}}) do
   local f=btn:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
   f:SetPoint("LEFT",btn,"LEFT",c[1],0);f:SetWidth(c[2]);f:SetJustifyH(j>=3 and "CENTER" or "LEFT");cells[j]=f
  end
  btn.cells=cells;rowButtons[i]=btn
 end
 -- Profession upgrade summary: next rank, skill needed, method and trainer.
 local upgrade=label("",29,-498,650,"GameFontNormalSmall")
 upgrade:SetTextColor(0.95,0.85,0.55)
 makeButton(browser,"Trainer List",690,-497,140,function()
  local n=liveRecipes.profession
  if n and professions[n] then showTrainerDirectory(n) end
 end)
 local footer=label("",29,-540,780,"GameFontHighlightSmall")
 browser.scrollOffset=0
 local scroll=CreateFrame("Slider","PBFCollectionScrollbar",browser,nil)
 scroll:SetPoint("TOPLEFT",browser,"TOPLEFT",452,-230)
 scroll:SetSize(16,227);scroll:SetValueStep(1)
 -- Standalone slider: the Blizzard scroll template calls SetVerticalScroll
 -- on a scroll frame and is incompatible with our virtualized row list.
 scroll:SetOrientation("VERTICAL")
 scroll:EnableMouse(true)
 scroll:SetFrameLevel(browser:GetFrameLevel()+8)
 scroll:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
 local thumb=scroll:GetThumbTexture()
 if thumb then thumb:SetSize(24,24);thumb:SetDrawLayer("OVERLAY") end
 local track=scroll:CreateTexture(nil,"BACKGROUND")
  track:SetAllPoints();track:SetTexture("Interface\\Buttons\\WHITE8X8")
  track:SetVertexColor(0.20,0.17,0.14,0.85)
  scroll:SetHitRectInsets(-5,-5,0,0)
  scroll:SetMinMaxValues(0,0)
 scroll:SetValue(0)
 scroll:SetScript("OnValueChanged",function(self,value)
  local offset=math.floor(value+0.5)
  if browser.scrollOffset~=offset then browser.scrollOffset=offset;browser.refresh() end
 end)
 -- Keep arrow controls AND a draggable slider thumb. No secure scroll template.
 local function arrow(name,anchor,y,delta)
  local b=CreateFrame("Button",name,browser,"UIPanelScrollUpButtonTemplate")
  b:ClearAllPoints();b:SetPoint("TOPLEFT",browser,"TOPLEFT",449,y)
  if delta>0 then
   b:SetNormalTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up")
   b:SetPushedTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Down")
   b:SetDisabledTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Disabled")
  end
  b:SetFrameLevel(scroll:GetFrameLevel()+1)
  b:SetScript("OnClick",function() scroll:SetValue(scroll:GetValue()+delta) end)
  return b
 end
 local upArrow=arrow("PBFCollectionScrollUp",browser,-204,-1)
 local downArrow=arrow("PBFCollectionScrollDown",browser,-463,1)

 browser:EnableMouseWheel(true)
 browser:SetScript("OnMouseWheel",function(self,delta)
  browser.scrollOffset=math.max(0,math.min(math.max(0,(browser.matchCount or 0)-#rowButtons),browser.scrollOffset-delta*3))
  browser.refresh()
 end)
 browser.refresh=function()
  local profile=viewedProfile()
  local profileSkills=viewedSkills()
  UIDropDownMenu_SetText(characterDropdown,profile and profile.name or "Current character")
  local recipes=liveRecipes.list or {}
  local name=liveRecipes.profession or "No profession saved"
  local gathering=gatheringProfessions[name]
  local knownCount=0
  for _,r in ipairs(recipes) do
   r.learnLevel=PBFRecipeLayout:GetLearnLevel(name,r.id)
   r.useLevel,r.useLevelLabel=PBFRecipeLayout:GetUseLevelSummary(name,r.id,r.client and r.client.outputs)
   if r.learned then knownCount=knownCount+1 end
  end
  -- A profession is unlearned only when the current character's profession
  -- API returned a usable skill list and the selected profession is absent.
  local professionUnlearned = professions[name] and profileSkills[name]==nil and profile and profile.skillsRecorded
  local function recipeStatus(r)
   if professionUnlearned then return "|cff999999Unlearned Profession|r" end
   if r.learned==true then return "|cff66ff99Known|r" end
   if r.learned==false then return "|cffffaa55Missing|r" end
   if r.unseen then return "|cff999999Unverified|r" end
   return "|cffaaaaaaNot Scanned|r"
  end
  local statusVerified=false
  for _,r in ipairs(recipes) do if r.learned~=nil then statusVerified=true;break end end
  browser.status:SetText((profile and profile.name or "?").." | "..name.."  |  "..(professionUnlearned and ("Unlearned Profession  |  "..#recipes.." recipes") or (statusVerified and (knownCount.." / "..#recipes.." Known") or (#recipes.." recipes; open this profession's window to detect known recipes")))..(liveRecipes.fromSnapshot and "  (saved)" or ""))
  if upgrade and professions[name] then upgrade:SetText(upgradeSummary(name)) elseif upgrade then upgrade:SetText("") end
  if gathering then browser.status:SetText((profile and profile.name or "?").." | "..name.."  |  Gathering  |  "..(profileSkills[name] and "Known Profession" or "Not recorded").."  |  "..#recipes.." verified crafts") end
  UIDropDownMenu_SetText(professionDropdown,name)
  filter:SetText("Status: "..({all="All",known="Known",missing="Missing",learnable="Skill Met"})[browser.filter])
  sourceButton:SetText("Source: "..(browser.sourceFilter=="all" and "All" or browser.sourceFilter))
  if liveRecipes.catalogUnavailable and not gathering then count:SetText("Catalog not yet verified for this profession; open its book to collect recipes.") end
  local matches={};local q=string.lower(search:GetText() or "")
  for _,r in ipairs(recipes) do
   local source=string.lower(tostring(r.source or "Unknown"))
   local eligible=r.learned==false and type(r.requiredSkill)=="number" and profileSkills[name] and profileSkills[name].value>=r.requiredSkill
   local statusOK=browser.filter=="all" or (browser.filter=="known" and not professionUnlearned and r.learned==true) or (browser.filter=="missing" and not professionUnlearned and r.learned==false) or (browser.filter=="learnable" and not professionUnlearned and eligible)
   if statusOK and (browser.sourceFilter=="all" or browser.sourceFilter==source) and (q=="" or string.find(string.lower(r.name),q,1,true) or string.find(tostring(r.id),q,1,true)) then matches[#matches+1]=r end
  end
  local spec=getSortSpec()
  local function statusRank(r)
   if professionUnlearned then return 2 end
   if r.learned==true then return 0 end
   if r.learned==false then return 1 end
   return 3
  end
  local function valueFor(r,key)
   if type(r)~="table" then return nil end
   if key=="status" then return statusRank(r) end
   if key=="skill" then
    return type(r.requiredSkill)=="number" and r.requiredSkill or nil
   end
   if key=="learnLevel" then return r.learnLevel end
   if key=="useLevel" then return r.useLevel end
   local value
   if key=="name" then value=r.name
   elseif key=="source" then value=r.source
   elseif key=="details" then value=r.sourceDetails
   elseif key=="location" then value=r.sourceLocation end
   if type(value)~="string" or value=="" or value=="Unknown" or value=="Not verified" then return nil end
   return string.lower(value)
  end
  local function compareKey(a,b,key,dir)
   local va,vb=valueFor(a,key),valueFor(b,key)
   -- Unknown values always last, even for descending sorts.
   if va==nil and vb~=nil then return false,true end
   if vb==nil and va~=nil then return true,true end
   if va==nil and vb==nil then return false,false end
   if va~=vb then
    if dir=="desc" then return va>vb,true end
    return va<vb,true
   end
   return false,false
  end
  table.sort(matches,function(a,b)
   local order=spec
   if #order==0 then
    order={{key="status",dir="asc"},{key="skill",dir="asc"},{key="name",dir="asc"}}
   end
   for _,entry in ipairs(order) do
    local result,decided=compareKey(a,b,entry.key,entry.dir)
    if decided then return result end
   end
   -- Stable deterministic tie-breakers; default behavior when user keys tie.
   local na,nb=string.lower(a.name or ""),string.lower(b.name or "")
   if na~=nb then return na<nb end
   return (a.id or 0)<(b.id or 0)
  end)
  for _,b in ipairs(sortButtons) do
   local suffix=""
   for i,entry in ipairs(spec) do
    if entry.key==b.sortKey then
     suffix=" "..(entry.dir=="asc" and "^" or "v")..( #spec>1 and tostring(i) or "")
     break
    end
   end
   b.label:SetText(b.title..suffix)
  end
  count:SetText(gathering and (#matches.." verified gathering crafts / utility abilities") or (#matches.." matching recipes"))
  groupButton:SetText(browser.grouped and "View: WoW Groups" or "View: Flat")
  local displayRows=PBFRecipeLayout:BuildRows(name,matches,browser.grouped,browser.collapsed)
  browser.matchCount=#displayRows
  local maxOffset=math.max(0,#displayRows-#rowButtons)
  browser.scrollOffset=math.max(0,math.min(browser.scrollOffset,maxOffset))
  scroll:SetMinMaxValues(0,maxOffset)
  scroll:SetValue(browser.scrollOffset)
  upArrow:SetEnabled(maxOffset>0)
  downArrow:SetEnabled(maxOffset>0)
  scroll:SetShown(maxOffset>0)
  local selected
  for _,r in ipairs(recipes) do if r.id==browser.selectedID then selected=r;break end end
  if not selected then selected=matches[1] end
  for i,btn in ipairs(rowButtons) do
   local r=displayRows[browser.scrollOffset+i]
   btn.selection:SetShown(r~=nil and not r.header and selected~=nil and r.id==selected.id)
   if r and r.header then
    btn.recipeID=nil;btn:Show()
    btn.cells[1]:SetText("|cffffd100"..(browser.collapsed[r.key] and "[+] " or "[-] ")..r.name.." ("..r.count..")|r")
    btn.cells[2]:SetText("");btn.cells[3]:SetText("");btn.cells[4]:SetText("");btn.cells[5]:SetText("")
    btn:SetScript("OnClick",function()
     browser.collapsed[r.key]=not browser.collapsed[r.key];browser.refresh()
    end)
   elseif r then
    btn.recipeID=r.id;btn:Show();btn.cells[1]:SetText(r.name)
    btn.cells[2]:SetText(recipeStatus(r))
    btn.cells[3]:SetText(r.requiredSkill and tostring(r.requiredSkill) or "?")
    btn.cells[4]:SetText(r.learnLevel and tostring(r.learnLevel) or "?")
    btn.cells[5]:SetText(r.useLevelLabel or "?")
    btn:SetScript("OnClick",function()
     browser.selectedID=r.id;PBFRecipeLayout:Refresh(name,r.id);detailsScroll:SetVerticalScroll(0)
     browser.refresh()
    end)
   else btn.recipeID=nil;btn:Hide() end
  end
  if selected then
   local source=selected.source or "Not documented yet"
   local text="|cffffd46a"..selected.name.."|r\n\n"..recipeStatus(selected)
   if selected.unseen then text=text.."\n|cff999999Not reported by this character's profession window; it may not be learnable.|r" end
   text=text.."\n\nRequired skill: "..(selected.requiredSkill or "Not available")
   text=text.."\nLevel required to learn: "..(selected.learnLevel or "Not reported by client")
   text=text..PBFRecipeLayout:UseLevelText(name,selected.id,selected.client and selected.client.outputs)
   local c=selected.client
   if c and type(c.low)=="number" and type(c.high)=="number" and c.low>0 then
    text=text.."\nSkill-up range: "..c.low.."-"..c.high.." |cff999999(client data, unverified)|r"
   end
   text=text.."\n\nSource: "..source.."\nTrainer / Vendor / Mob: "..(selected.sourceDetails or "Not verified").."\nLocation: "..(selected.sourceLocation or "Not verified")
   if PBFObservationCollector and PBFObservationCollector.GetVendorCandidateSummary then
    local observed=PBFObservationCollector:GetVendorCandidateSummary(selected.id)
    if observed then text=text..observed end
   end
   text=text..PBFRecipeLayout:ReagentText(name,selected.id)
   text=text.."\n\nSpell ID: "..selected.id
   if c and type(c.outputs)=="table" and #c.outputs>0 then text=text.."\nOutput item ID: "..table.concat(c.outputs,", ") end
   text=text.."\n|cff999999Look up: /profbar wowhead "..selected.id.."|r"
   setDetailsText(text)
  elseif gathering then
   local skill=profileSkills[name]
   local progress=skill and ((skill.value or 0).." / "..(skill.max or skill.maxValue or "?")) or "Not learned / not detected"
   setDetailsText("|cffffd46a"..name.." - Gathering|r\n\nCurrent skill: "..progress.."\n\n"..gatheringNotes[name].."\n\nNo verified crafting or camp-object abilities have been collected for this profession.\n\nGatherable resources, minimum skill and zone information will appear here when a verified Forever resource dataset is available. No unverified locations are displayed.")
  else setDetailsText("No recipes match your filters.") end
  footer:SetText(gathering and ("Gathering overview  |  "..( #recipes>0 and "Verified utility crafts shown" or "Resource database pending verification")) or ("Scroll to browse  |  Click headers to sort; Shift-click adds sort  |  Skill / Levels ? = not reported  |  Sources shown only where documented"))
 end
 search:SetScript("OnTextChanged",function() browser.page=1;browser.scrollOffset=0;browser.refresh() end)
 browser:Hide()
end
-- Recipe Finder entry points: bar right-click, minimap right-click, /profbar recipes.
showRecipeFinder=function(name)
 queueKnownSpellScan()
 if not browser then chat("Recipe Finder is not ready yet.");return end
 if name and professions[name] and browser.selectProfession then browser.selectProfession(name) else browser.refresh() end
 browser:Show()
end
toggleRecipeFinder=function()
 if not browser then chat("Recipe Finder is not ready yet.");return end
 if browser:IsShown() then browser:Hide();return end
 local name=PBFDB and PBFDB.selectedCollection
 if not (name and professions[name]) then
  local known={}
  for n in pairs(viewedSkills()) do if professions[n] then known[#known+1]=n end end
  table.sort(known)
  name=known[1] or "Cooking"
 end
 showRecipeFinder(name)
end
-- Settings UI and minimap launcher, using legacy-client UI primitives.
local function toggleSettings()
 if not settings then return end
 if settings:IsShown() then settings:Hide() else settings:Show() end
end
local function addCheck(parent,label,y,get,set)
 local b=CreateFrame("CheckButton",nil,parent,"UICheckButtonTemplate")
 b:SetPoint("TOPLEFT",parent,"TOPLEFT",22,y); b:SetWidth(24); b:SetHeight(24)
 local t=parent:CreateFontString(nil,"OVERLAY","GameFontHighlight")
 t:SetPoint("LEFT",b,"RIGHT",5,0); t:SetText(label)
 b:SetScript("OnClick",function(self, arg1) set(self:GetChecked()==1 or self:GetChecked()==true); scanSkills(true) end)
 parent.checks=parent.checks or {}; table.insert(parent.checks,{button=b,get=get})
 return b
end
local function createBarPicker()
 barPicker=CreateFrame("Frame","PBFBarPicker",UIParent,"BackdropTemplate")
 barPicker:SetSize(400,460)
 barPicker:SetPoint("CENTER",UIParent,"CENTER",430,0)
 barPicker:SetFrameStrata("DIALOG")
 barPicker:SetBackdrop({bgFile="Interface\\DialogFrame\\UI-DialogBox-Background",edgeFile="Interface\\DialogFrame\\UI-DialogBox-Border",tile=true,tileSize=32,edgeSize=32,insets={left=11,right=12,top=12,bottom=11}})
 barPicker:EnableMouse(true);barPicker:SetMovable(true);barPicker:RegisterForDrag("LeftButton")
 barPicker:SetScript("OnDragStart",function(self) self:StartMoving() end)
 barPicker:SetScript("OnDragStop",function(self) self:StopMovingOrSizing() end)
 local title=barPicker:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
 title:SetPoint("TOP",barPicker,"TOP",0,-18);title:SetText("Visible Bars & Order")
 makeButton(barPicker,"X",358,-12,25,function() barPicker:Hide() end)
 local hint=barPicker:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
 hint:SetPoint("TOP",barPicker,"TOP",0,-45);hint:SetText("Check to display. Up/Down reorders within each category.")
 barPicker.rows={}
 for i=1,12 do
  local cb=CreateFrame("CheckButton",nil,barPicker,"UICheckButtonTemplate")
  cb:SetSize(24,24);cb:SetPoint("TOPLEFT",barPicker,"TOPLEFT",23,-65-(i-1)*28)
  local label=barPicker:CreateFontString(nil,"OVERLAY","GameFontHighlight")
  label:SetPoint("LEFT",cb,"RIGHT",7,0);label:SetWidth(217);label:SetJustifyH("LEFT")
  cb:SetScript("OnClick",function(self)
   if self.skillName then PBFDB.hiddenBars[self.skillName]=not self:GetChecked();redraw() end
  end)
  local up=makeButton(barPicker,"Up",294,-65-(i-1)*28,38,function()
   if cb.skillName and moveSkill(cb.skillName,-1) then redraw();barPicker:refresh() end
  end)
  local down=makeButton(barPicker,"Down",335,-65-(i-1)*28,43,function()
   if cb.skillName and moveSkill(cb.skillName,1) then redraw();barPicker:refresh() end
  end)
  barPicker.rows[i]={check=cb,label=label,up=up,down=down}
 end
 barPicker.page=1
 local pageLabel=barPicker:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
 pageLabel:SetPoint("BOTTOM",barPicker,"BOTTOM",0,45)
 barPicker.refresh=function(self)
  local entries=orderedVisibleSkills(true)
  local totalPages=math.max(1,math.ceil(#entries/12))
  self.page=math.max(1,math.min(self.page,totalPages))
  for i,row in ipairs(self.rows) do
   local index=(self.page-1)*12+i
   local entry=entries[index]
   local name=entry and entry.name
   if name then
    row.check.skillName=name;row.check:SetChecked(not PBFDB.hiddenBars[name]);row.check:Show()
    row.label:SetText(name);row.label:Show()
    row.up:Show();row.down:Show()
    row.up:SetEnabled(entries[index-1]~=nil and entries[index-1].group==entry.group)
    row.down:SetEnabled(entries[index+1]~=nil and entries[index+1].group==entry.group)
   else row.check.skillName=nil;row.check:Hide();row.label:Hide();row.up:Hide();row.down:Hide() end
  end
  pageLabel:SetText("Page "..self.page.." of "..totalPages)
 end
 makeButton(barPicker,"<",40,-392,55,function() barPicker.page=barPicker.page-1;barPicker:refresh() end)
 makeButton(barPicker,">",245,-392,55,function() barPicker.page=barPicker.page+1;barPicker:refresh() end)
 barPicker:SetScript("OnShow",function(self) self:refresh() end)
 barPicker:Hide()
end
-- Editable numeric values: Enter or clicking away commits, Escape restores.
local function addNumericInput(parent, y, key, minimum, maximum, percent, integer)
 local edit=CreateFrame("EditBox",nil,parent,"InputBoxTemplate")
 edit:SetSize(54,22)
 edit:SetPoint("TOPLEFT",parent,"TOPLEFT",347,y)
 edit:SetAutoFocus(false)
 edit:SetMaxLetters(7)
 edit:SetJustifyH("CENTER")
 local function display()
  local v=PBFDB[key]
  if percent then return tostring(math.floor(v*100+0.5)) end
  if integer then return tostring(math.floor(v+0.5)) end
  return string.format("%.2f",v):gsub("0+$",""):gsub("%.$","")
 end
 local function commit(self)
  local n=tonumber(self:GetText())
  if n then
   if percent then n=n/100 end
   n=math.max(minimum,math.min(maximum,n))
   if integer then n=math.floor(n+0.5) end
   PBFDB[key]=n
   redraw()
  else
   chat("Invalid number; value restored.")
  end
  self:ClearFocus()
  parent:refresh()
 end
 edit:SetScript("OnEnterPressed",commit)
 edit:SetScript("OnEscapePressed",function(self) self:SetText(display());self:ClearFocus() end)
 edit:SetScript("OnEditFocusLost",function(self)
  if self:GetText()~=display() then commit(self) end
 end)
 edit.refresh=function(self)
  if not self:HasFocus() then self:SetText(display()) end
 end
 parent.numericInputs=parent.numericInputs or {}
 table.insert(parent.numericInputs,edit)
 edit:refresh()
 return edit
end
local fontSettings
local function showFontSettings()
 if fontSettings then fontSettings:Show();fontSettings:refresh();return end
 local frame=CreateFrame("Frame","PBFFontSettings",UIParent,"BackdropTemplate")
 fontSettings=frame
 frame:SetSize(420,420);frame:SetPoint("CENTER",UIParent,"CENTER",0,0);frame:SetFrameStrata("DIALOG")
 frame:SetBackdrop({bgFile="Interface\\DialogFrame\\UI-DialogBox-Background",edgeFile="Interface\\DialogFrame\\UI-DialogBox-Border",tile=true,tileSize=32,edgeSize=32,insets={left=11,right=12,top=12,bottom=11}})
 frame:EnableMouse(true);frame:SetMovable(true);frame:RegisterForDrag("LeftButton")
 frame:SetScript("OnDragStart",function(self) self:StartMoving() end)
 frame:SetScript("OnDragStop",function(self) self:StopMovingOrSizing() end)
 local heading=frame:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
 heading:SetPoint("TOP",frame,"TOP",0,-20);heading:SetText("Fonts & Colors")
 makeButton(frame,"X",380,-13,24,function() frame:Hide() end)
 local choices={
  {label="Blizzard font",key="displayFont",default="default",options=displayFonts},
  {label="Font color",key="fontColor",default="style",options=displayColors},
  {label="Bar colors",key="barPalette",default="style",options=barPalettes},
  {label="Capitalization",key="fontCase",default="style",options={
   {key="style",name="Style default"},{key="normal",name="Normal"},{key="uppercase",name="UPPERCASE"}}}
 }
 frame.dropdowns={}
 for i,choice in ipairs(choices) do
  local y=-63-(i-1)*37
  local label=frame:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
  label:SetPoint("TOPLEFT",frame,"TOPLEFT",25,y-9);label:SetText(choice.label)
  local dropdown=CreateFrame("Frame",nil,frame,"UIDropDownMenuTemplate")
  dropdown:SetPoint("TOPLEFT",frame,"TOPLEFT",198,y)
  UIDropDownMenu_SetWidth(dropdown,165)
  UIDropDownMenu_Initialize(dropdown,function()
   for _,option in ipairs(choice.options) do
    local info=UIDropDownMenu_CreateInfo();info.text=option.name
    info.checked=(PBFDB[choice.key] or choice.default)==option.key
    info.func=function()
     PBFDB[choice.key]=option.key;redraw();frame:refresh();CloseDropDownMenus()
    end
    UIDropDownMenu_AddButton(info)
   end
  end)
  frame.dropdowns[#frame.dropdowns+1]={dropdown=dropdown,choice=choice}
 end
 local function sizeControl(label,key,y)
  local text=frame:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
  text:SetPoint("TOPLEFT",frame,"TOPLEFT",25,y-6);text:SetText(label.." (8–24)")
  makeButton(frame,"-",245,y,42,function() PBFDB[key]=math.max(8,PBFDB[key]-1);redraw();frame:refresh() end)
  makeButton(frame,"+",295,y,42,function() PBFDB[key]=math.min(24,PBFDB[key]+1);redraw();frame:refresh() end)
  addNumericInput(frame,y,key,8,24,false,true)
 end
 sizeControl("Bar font size","barFontSize",-224)
 sizeControl("Header font size","headerFontSize",-261)
 local backgroundLabel=frame:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
 backgroundLabel:SetPoint("TOPLEFT",frame,"TOPLEFT",25,-307);backgroundLabel:SetText("Panel background")
 local swatch=frame:CreateTexture(nil,"ARTWORK")
 swatch:SetSize(18,18);swatch:SetPoint("TOPLEFT",frame,"TOPLEFT",170,-303)
 local function backgroundChanged() redraw();frame:refresh() end
 makeButton(frame,"Choose...",198,-300,90,function()
  if not choosePanelBackground(backgroundChanged) then chat("The Blizzard color picker is unavailable on this client.") end
 end)
 makeButton(frame,"Style default",296,-300,105,function()
  if ColorPickerFrame and ColorPickerFrame:IsShown() and ColorPickerFrame.OnCancel then ColorPickerFrame:OnCancel() end
  PBFDB.panelBackgroundColor=nil;backgroundChanged()
 end)
 local note=frame:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
 note:SetPoint("TOPLEFT",frame,"TOPLEFT",25,-344);note:SetWidth(370)
 note:SetText("For clear contrast: White or Ivory text + Dark Profession, Slate, or Midnight Blue bars. Settings save per character.")
 frame.refresh=function(self)
  local background=panelBackgroundColor()
  swatch:SetColorTexture(background[1],background[2],background[3],1)
  for _,entry in ipairs(self.dropdowns) do
   local choice=entry.choice;local key=PBFDB[choice.key] or choice.default
   local name=choice.options[1].name
   for _,option in ipairs(choice.options) do if option.key==key then name=option.name;break end end
   UIDropDownMenu_SetText(entry.dropdown,name)
  end
  for _,edit in ipairs(self.numericInputs or {}) do edit:refresh() end
  if settings and settings:IsShown() then settings:refresh() end
 end
 frame:SetScript("OnShow",function(self) self:refresh() end)
 frame:refresh()
end
local setupSettings
local function showSetupSettings()
 if setupSettings then setupSettings:Show();setupSettings:refresh();return end
 local frame=CreateFrame("Frame","PBFSavedSetups",UIParent,"BackdropTemplate")
 setupSettings=frame
 frame:SetSize(440,350);frame:SetPoint("CENTER",UIParent,"CENTER",0,0);frame:SetFrameStrata("DIALOG")
 frame:SetBackdrop({bgFile="Interface\\DialogFrame\\UI-DialogBox-Background",edgeFile="Interface\\DialogFrame\\UI-DialogBox-Border",tile=true,tileSize=32,edgeSize=32,insets={left=11,right=12,top=12,bottom=11}})
 frame:EnableMouse(true);frame:SetMovable(true);frame:RegisterForDrag("LeftButton")
 frame:SetScript("OnDragStart",function(self) self:StartMoving() end)
 frame:SetScript("OnDragStop",function(self) self:StopMovingOrSizing() end)
 local heading=frame:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
 heading:SetPoint("TOP",frame,"TOP",0,-20);heading:SetText("Saved Setups")
 makeButton(frame,"X",400,-13,24,function() frame:Hide() end)
 local selected=PBFAccountDB.sharedDisplaySetup
 local dropdown=CreateFrame("Frame",nil,frame,"UIDropDownMenuTemplate")
 dropdown:SetPoint("TOPLEFT",frame,"TOPLEFT",9,-61);UIDropDownMenu_SetWidth(dropdown,370)
 local nameBox=CreateFrame("EditBox",nil,frame,"InputBoxTemplate")
 nameBox:SetPoint("TOPLEFT",frame,"TOPLEFT",31,-117);nameBox:SetSize(377,24)
 nameBox:SetAutoFocus(false);nameBox:SetMaxLetters(40)
 local label=frame:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
 label:SetPoint("TOPLEFT",frame,"TOPLEFT",25,-98);label:SetText("Setup name (save again to update an existing setup)")
 local function apply()
  defaults();titleVisible=nil
  setPosition(panel,"panel",0,80);redraw();placeMinimapButton()
  if settings then settings:refresh() end
  if barPicker and barPicker:IsShown() then barPicker:refresh() end
  if fontSettings and fontSettings:IsShown() then fontSettings:refresh() end
 end
 UIDropDownMenu_Initialize(dropdown,function()
  for _,name in ipairs(PBFSetupProfiles:List(PBFAccountDB)) do
   local info=UIDropDownMenu_CreateInfo();info.text=name;info.checked=selected==name
   info.func=function() selected=name;nameBox:SetText(name);frame:refresh();CloseDropDownMenus() end
   UIDropDownMenu_AddButton(info)
  end
 end)
 makeButton(frame,"Save Current",25,-155,120,function()
  local ok,name=PBFSetupProfiles:Save(PBFAccountDB,PBFDB,nameBox:GetText())
  if not ok then chat(name);return end
  selected=name;nameBox:SetText(name);nameBox:ClearFocus();frame:refresh();chat("Saved setup: "..name)
 end)
 makeButton(frame,"Load",156,-155,120,function()
  local ok,reason=PBFSetupProfiles:Load(PBFAccountDB,PBFDB,selected)
  if ok then apply();chat("Loaded setup: "..selected) else chat(reason) end
 end)
 makeButton(frame,"Delete",287,-155,120,function()
  if selected and PBFSetupProfiles:Remove(PBFAccountDB,selected) then
   selected=nil;nameBox:SetText("");frame:refresh()
  end
 end)
 local shared=addCheck(frame,"Use this setup on all characters",-202,
  function() return selected~=nil and PBFAccountDB.sharedDisplaySetup==selected end,
  function(value)
   if value then
    if not selected or not PBFSetupProfiles:SetShared(PBFAccountDB,selected) then chat("Save or select a setup first.")
    else PBFSetupProfiles:Load(PBFAccountDB,PBFDB,selected);apply() end
   elseif selected and PBFAccountDB.sharedDisplaySetup==selected then PBFSetupProfiles:SetShared(PBFAccountDB,nil) end
   frame:refresh()
  end)
 local note=frame:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
 note:SetPoint("TOPLEFT",frame,"TOPLEFT",25,-248);note:SetWidth(390)
 note:SetText("Setups are available to every character. A shared setup loads at login. Save again to share later changes. Recipe knowledge and observations stay separate.")
 frame.refresh=function(self)
  UIDropDownMenu_SetText(dropdown,selected or "Select a saved setup")
  shared:SetChecked(selected~=nil and PBFAccountDB.sharedDisplaySetup==selected)
 end
 if selected then nameBox:SetText(selected) end
 frame:SetScript("OnShow",function(self) self:refresh() end)
 frame:refresh()
end
local function createSettings()
 settings=CreateFrame("Frame","PBFSettingsFrame",UIParent,"BackdropTemplate")
 settings:SetWidth(420);settings:SetHeight(720)
 settings:SetPoint("CENTER",UIParent,"CENTER",0,0)
 settings:SetFrameStrata("DIALOG")
 settings:SetBackdrop({bgFile="Interface\\DialogFrame\\UI-DialogBox-Background",edgeFile="Interface\\DialogFrame\\UI-DialogBox-Border",tile=true,tileSize=32,edgeSize=32,insets={left=11,right=12,top=12,bottom=11}})
 settings:EnableMouse(true);settings:SetMovable(true);settings:RegisterForDrag("LeftButton")
 settings:SetScript("OnDragStart",function(self, arg1) self:StartMoving() end)
 settings:SetScript("OnDragStop",function(self, arg1) self:StopMovingOrSizing() end)
 local heading=settings:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
 heading:SetPoint("TOP",settings,"TOP",0,-19);heading:SetText("ProfessionBars Forever")
 local intro=settings:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
 intro:SetPoint("TOP",settings,"TOP",0,-48);intro:SetText("Drag bars when unlocked. Reopen settings with /profbar.")
 makeButton(settings,"X",380,-13,24,function(self, arg1) settings:Hide() end)
 makeButton(settings,"Compact Panel",22,-77,180,function(self, arg1) PBFDB.mode="compact";redraw();settings:refresh() end)
 makeButton(settings,"Individual Bars",218,-77,180,function(self, arg1) PBFDB.mode="individual";redraw();settings:refresh() end)
 local mode=settings:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
 mode:SetPoint("TOP",settings,"TOP",0,-109)
 settings.modeLabel=mode
 local styleLabel=settings:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
 styleLabel:SetPoint("TOPLEFT",settings,"TOPLEFT",25,-137);styleLabel:SetText("Display style")
 local styleDropdown=CreateFrame("Frame","PBFDisplayStyleDropdown",settings,"UIDropDownMenuTemplate")
 styleDropdown:SetPoint("TOPLEFT",settings,"TOPLEFT",198,-128)
 UIDropDownMenu_SetWidth(styleDropdown,165)
 UIDropDownMenu_Initialize(styleDropdown,function()
  for _,key in ipairs(displayStyleOrder) do
   local style=displayStyles[key]
   local info=UIDropDownMenu_CreateInfo()
   info.text=style.name;info.checked=PBFDB.displayStyle==key
   info.func=function() PBFDB.displayStyle=key;titleVisible=nil;redraw();settings:refresh();CloseDropDownMenus() end
   UIDropDownMenu_AddButton(info)
  end
 end)
 settings.styleDropdown=styleDropdown
 makeButton(settings,"Fonts & Colors",22,-161,180,showFontSettings)
 makeButton(settings,"Saved Setups",218,-161,180,showSetupSettings)

 addCheck(settings,"Show optional weapon skills",-191,function(self, arg1) return PBFDB.weapons end,function(v) PBFDB.weapons=v end)
 addCheck(settings,"Flash and +1 on skill gains",-217,function(self, arg1) return PBFDB.glow end,function(v) PBFDB.glow=v; if not v then for _,bar in pairs(bars) do bar.gainTime=0;bar.flash:Hide();bar.gainShine:SetAlpha(0);bar.gainBorder:SetAlpha(0);bar.gainFillStart=nil;bar.gainFillTarget=nil;restoreBarBorder(bar) end;redraw() end end)
 addCheck(settings,"Lock bar positions",-243,function(self, arg1) return PBFDB.locked end,function(v) PBFDB.locked=v end)
 addCheck(settings,"Show title (compact panel)",-269,function() return PBFDB.showTitle end,function(v) PBFDB.showTitle=v;titleVisible=nil;refreshHover();redraw() end)
 addCheck(settings,"Title only on hover",-295,function() return PBFDB.titleOnHover end,function(v) PBFDB.titleOnHover=v;titleVisible=nil;refreshHover();redraw() end)
 addCheck(settings,"Show category labels (compact panel)",-321,function() return PBFDB.showGroupLabels end,function(v) PBFDB.showGroupLabels=v;redraw() end)
 addCheck(settings,"Show minimap button",-347,function() return not PBFDB.minimapHidden end,function(v)
  PBFDB.minimapHidden=not v;PBFDB.showMinimap=v;placeMinimapButton()
 end)
 local width=settings:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
 width:SetPoint("TOPLEFT",settings,"TOPLEFT",25,-401);settings.widthLabel=width
 makeButton(settings,"-",245,-393,42,function(self, arg1) PBFDB.width=math.max(180,PBFDB.width-20);redraw();settings:refresh() end)
 makeButton(settings,"+",295,-393,42,function(self, arg1) PBFDB.width=math.min(400,PBFDB.width+20);redraw();settings:refresh() end)
 local barScale=settings:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
 barScale:SetPoint("TOPLEFT",settings,"TOPLEFT",25,-435);settings.barScaleLabel=barScale
 makeButton(settings,"-",245,-427,42,function() PBFDB.barScale=math.max(0.5,math.floor((PBFDB.barScale-0.1)*10+0.5)/10);redraw();settings:refresh() end)
 makeButton(settings,"+",295,-427,42,function() PBFDB.barScale=math.min(2.5,math.floor((PBFDB.barScale+0.1)*10+0.5)/10);redraw();settings:refresh() end)
 local barOpacity=settings:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
 barOpacity:SetPoint("TOPLEFT",settings,"TOPLEFT",25,-469);settings.barOpacityLabel=barOpacity
 makeButton(settings,"-",245,-461,42,function() PBFDB.barOpacity=math.max(0.2,math.floor(PBFDB.barOpacity*20+0.5)/20-0.05);redraw();settings:refresh() end)
 makeButton(settings,"+",295,-461,42,function() PBFDB.barOpacity=math.min(1,math.floor(PBFDB.barOpacity*20+0.5)/20+0.05);redraw();settings:refresh() end)
 local panelOpacity=settings:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
 panelOpacity:SetPoint("TOPLEFT",settings,"TOPLEFT",25,-503);settings.panelOpacityLabel=panelOpacity
 makeButton(settings,"-",245,-495,42,function() PBFDB.panelOpacity=math.max(0,math.floor(PBFDB.panelOpacity*20+0.5)/20-0.05);redraw();settings:refresh() end)
 makeButton(settings,"+",295,-495,42,function() PBFDB.panelOpacity=math.min(1,math.floor(PBFDB.panelOpacity*20+0.5)/20+0.05);redraw();settings:refresh() end)
 addNumericInput(settings,-393,"width",180,400,false,true)
 addNumericInput(settings,-427,"barScale",0.5,2.5,false,false)
 addNumericInput(settings,-461,"barOpacity",0.2,1,true,true)
 addNumericInput(settings,-495,"panelOpacity",0,1,true,true)
 local groupLabelSize=settings:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
 groupLabelSize:SetPoint("TOPLEFT",settings,"TOPLEFT",25,-537);settings.groupLabelSizeLabel=groupLabelSize
 makeButton(settings,"-",245,-529,42,function() PBFDB.headerFontSize=math.max(8,PBFDB.headerFontSize-1);redraw();settings:refresh() end)
 makeButton(settings,"+",295,-529,42,function() PBFDB.headerFontSize=math.min(24,PBFDB.headerFontSize+1);redraw();settings:refresh() end)
 makeButton(settings,"Reset Positions",120,-605,180,function(self, arg1) PBFDB.positions={};setPosition(panel,"panel",0,80);redraw();chat("Bar positions reset") end)
 makeButton(settings,"Choose Bars & Order",22,-571,376,function() barPicker:Show();barPicker:refresh() end)
 makeButton(settings,"Recipe Finder",22,-635,180,function() toggleRecipeFinder() end)
 makeButton(settings,"Client Catalog",218,-635,180,function() if type(PBFToggleCandidateCatalog)=="function" then PBFToggleCandidateCatalog() end end)
 local note=settings:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
 note:SetPoint("TOP",settings,"TOP",0,-670);note:SetWidth(375)
 note:SetText("Recipe Finder: also right-click a profession bar or the minimap icon. Catalog data is unverified.")
 settings.refresh=function(self, arg1) settings.modeLabel:SetText("Display: "..PBFDB.mode)
  UIDropDownMenu_SetText(self.styleDropdown,currentDisplayStyle().name)
  settings.widthLabel:SetText("Bar width: "..PBFDB.width)
  settings.barScaleLabel:SetText("Bar height scale: "..PBFDB.barScale)
  settings.barOpacityLabel:SetText("Bar opacity: "..math.floor(PBFDB.barOpacity*100+0.5).."%")
  settings.groupLabelSizeLabel:SetText("Header font size: "..PBFDB.headerFontSize)
  settings.panelOpacityLabel:SetText("Panel opacity: "..math.floor(PBFDB.panelOpacity*100+0.5).."%")
  for _,c in ipairs(settings.checks) do c.button:SetChecked(c.get()) end
  for _,edit in ipairs(settings.numericInputs or {}) do edit:refresh() end
 end
 settings:SetScript("OnShow",function(self) self:refresh() end)
 settings:Hide()
end
placeMinimapButton=function()
 if not minimapButton or not Minimap then return end
 local width,height=Minimap:GetWidth(),Minimap:GetHeight()
 if not width or not height or width<=0 or height<=0 then return end
 -- Standard minimap-button artwork size; inherit parent scaling once.
 -- Enlarging only the map dimensions must not enlarge our icon relative to its neighbors.
 local factor=1
 local angle=(PBFDB.minimapAngle or 225)*math.pi/180
 local x,y=math.cos(angle),math.sin(angle)
 if type(GetMinimapShape)=="function" and GetMinimapShape()=="SQUARE" then
  local edge=math.max(math.abs(x),math.abs(y));x=x/edge;y=y/edge
 end
 minimapButton:SetSize(31*factor,31*factor)
 minimapButton.icon:SetSize(19*factor,19*factor)
 minimapButton.border:SetSize(53*factor,53*factor)
 minimapButton.border:ClearAllPoints()
 minimapButton.border:SetPoint("CENTER",minimapButton,"CENTER",10*factor,-10*factor)
 minimapButton:ClearAllPoints()
 minimapButton:SetPoint("CENTER",Minimap,"CENTER",x*(width/2+8*factor),y*(height/2+8*factor))
 if PBFDB.minimapHidden then
  minimapButton.dragging=false;minimapButton:Hide()
 else minimapButton:Show() end
end
local function createMinimapButton()
 if not Minimap then return end
 minimapButton=CreateFrame("Button","PBFMinimapButton",Minimap)
 minimapButton:SetScale(1)
 if minimapButton.SetIgnoreParentScale then minimapButton:SetIgnoreParentScale(false) end
 minimapButton:SetFrameStrata("MEDIUM")
 minimapButton:SetFrameLevel(Minimap:GetFrameLevel()+8)
 local icon=minimapButton:CreateTexture(nil,"ARTWORK")
 icon:SetPoint("CENTER",minimapButton,"CENTER",0,0)
 icon:SetTexture("Interface\\AddOns\\ProfessionBarsForever\\ProfessionIcon.tga")
 local border=minimapButton:CreateTexture(nil,"OVERLAY")
 border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
 minimapButton.icon=icon;minimapButton.border=border
 minimapButton:RegisterForClicks("LeftButtonUp","RightButtonUp")
 minimapButton:RegisterForDrag("LeftButton")
 minimapButton:SetScript("OnClick",function(self,button)
  if button=="RightButton" and toggleRecipeFinder then toggleRecipeFinder() else toggleSettings() end
 end)
 minimapButton:SetScript("OnDragStart",function(self) self.dragging=true end)
 minimapButton:SetScript("OnDragStop",function(self)
  self.dragging=false
 end)
 minimapButton:SetScript("OnUpdate",function(self)
  if not self.dragging then return end
  local x,y=GetCursorPosition()
  local scale=Minimap:GetEffectiveScale()
  local mx,my=Minimap:GetCenter()
  local width,height=Minimap:GetWidth(),Minimap:GetHeight()
  if not scale or scale<=0 or not mx or not my or width<=0 or height<=0 then return end
  local factor=1
  local dx=(x/scale-mx)/(width/2+8*factor)
  local dy=(y/scale-my)/(height/2+8*factor)
  if dx==0 and dy==0 then return end
  local angle
  if math.atan2 then angle=math.atan2(dy,dx)
  elseif dx==0 then angle=dy>0 and math.pi/2 or -math.pi/2
  else angle=math.atan(dy/dx);if dx<0 then angle=angle+math.pi end end
  PBFDB.minimapAngle=angle*180/math.pi
  placeMinimapButton()
 end)
 minimapButton:SetScript("OnEnter",function(self)
  GameTooltip:SetOwner(self,"ANCHOR_LEFT")
  GameTooltip:AddLine("ProfessionBars Forever")
  GameTooltip:AddLine("Left-click: Settings",1,1,1)
  GameTooltip:AddLine("Right-click: Recipe Finder",1,1,1)
  GameTooltip:AddLine("Drag: Move around minimap",1,1,1)
  GameTooltip:Show()
 end)
 minimapButton:SetScript("OnLeave",function() GameTooltip:Hide() end)
 if type(Minimap.HookScript)=="function" then
  Minimap:HookScript("OnSizeChanged",function() placeMinimapButton() end)
 end
 -- Covers minimap addons which alter geometry without firing size events.
 local watcher=CreateFrame("Frame",nil,Minimap)
 local elapsed,lastWidth,lastHeight=0,Minimap:GetWidth(),Minimap:GetHeight()
 watcher:SetScript("OnUpdate",function(self,dt)
  elapsed=elapsed+dt;if elapsed<0.5 then return end;elapsed=0
  local width,height=Minimap:GetWidth(),Minimap:GetHeight()
  if width~=lastWidth or height~=lastHeight then
   lastWidth,lastHeight=width,height;placeMinimapButton()
  end
 end)
 placeMinimapButton()
end
-- Diagnostic only: enumerate live character UI descendants without assuming tab names.
-- Run on Equipment and again on Skills; output is limited to avoid chat flooding.
local function debugCharacterTabs()
 local root=_G.CharacterFrame
 if not root then chat("DEBUGTABS: CharacterFrame unavailable; open Character window first") return end
 chat("DEBUGTABS: selectedTab="..tostring(root.selectedTab).." visible="..tostring(root:IsShown()))
 local found,seen=0,0
 local function walk(frame,depth)
  if not frame or depth>5 or seen>=300 or found>=22 then return end
  seen=seen+1
  local name=(type(frame.GetName)=="function" and frame:GetName()) or "(unnamed)"
  local textValue=nil
  if type(frame.GetText)=="function" then
   local ok,v=pcall(frame.GetText,frame)
   if ok and type(v)=="string" and v~="" then textValue=v end
  end
  local hasClick=false
  if type(frame.GetScript)=="function" then
   local ok,v=pcall(frame.GetScript,frame,"OnClick")
   hasClick=ok and type(v)=="function"
  end
  local lower=string.lower(tostring(name).." "..tostring(textValue or ""))
  local relevant=hasClick or string.find(lower,"skill",1,true) or string.find(lower,"tab",1,true)
  if relevant then
   found=found+1
   local visible=type(frame.IsShown)=="function" and frame:IsShown() or false
   local id=type(frame.GetID)=="function" and frame:GetID() or "?"
   chat("DT"..found.." d"..depth.." "..tostring(name).." id="..tostring(id).." shown="..tostring(visible).." click="..tostring(hasClick).." text="..tostring(textValue or "-"))
  end
  if type(frame.GetChildren)=="function" then
   local children={frame:GetChildren()}
   for i=1,#children do if found>=22 or seen>=300 then break end walk(children[i],depth+1) end
  end
 end
 walk(root,0)
 chat("DEBUGTABS: matched="..found.." scanned="..seen.." (run once on Equipment and once on Skills)")
end
-- Diagnostic only: report actual client navigation handlers without changing tabs.
local function inspectCharacterUI()
 local root=_G.CharacterFrame
 if not root then chat("INSPECT: open the Character window first") return end
 chat("INSPECT: selectedTab="..tostring(root.selectedTab).." shown="..tostring(root:IsShown()))
 local names={"CharacterFrame","CharacterFrameModeTabs","CharacterFrameModeTab1","CharacterFrameModeTab3","PaperDollFrame","CharacterSkillsFrame","CharacterFrameTab3","SkillFrame"}
 for _,name in ipairs(names) do
  local f=_G[name]
  if f then
   local id="?";if type(f.GetID)=="function" then local ok,v=pcall(f.GetID,f);if ok then id=tostring(v) end end
   local parent="-";if type(f.GetParent)=="function" then local ok,v=pcall(f.GetParent,f);if ok and v and type(v.GetName)=="function" then parent=tostring(v:GetName()) end end
   local scripts={}
   if type(f.GetScript)=="function" then
    for _,event in ipairs({"OnClick","OnMouseDown","OnMouseUp","OnShow"}) do
     local ok,v=pcall(f.GetScript,f,event)
     if ok and type(v)=="function" then table.insert(scripts,event) end
    end
   end
   chat("INSPECT "..name.." id="..id.." parent="..parent.." scripts="..table.concat(scripts,","))
  else chat("INSPECT "..name.." = nil") end
 end
 local functions={"CharacterFrame_OnClick","CharacterFrameModeTab_OnClick","CharacterFrameModeTabs_OnClick","CharacterFrame_SelectTab","CharacterFrame_SetTab","CharacterFrame_Update","CharacterFrame_UpdateTabs","CharacterFrame_ShowSubFrame","PaperDollFrame_SetTab","PanelTemplates_SetTab","ToggleCharacter"}
 for _,name in ipairs(functions) do if type(_G[name])=="function" then chat("INSPECT fn "..name.." = function") end end
 chat("INSPECT: done; run once on Equipment and once on Skills")
end
-- Temporary character-tab trace; observes real mouse events without simulating clicks.
local traceActive=false
local traceWatch=nil
local traceHooks={}
local traceLastTab=nil
local traceTicks=0
local function traceTabValue()
 local c=_G.CharacterFrame
 return c and tostring(c.selectedTab) or "nil"
end
local function traceLog(message)
 chat("TRACE: "..message.." selectedTab="..traceTabValue())
end
local function traceStart()
 if traceActive then traceLog("already active; click Equipment then Skills") return end
 local c=_G.CharacterFrame
 if not c then chat("TRACE: open Character first") return end
 traceActive=true
 traceLastTab=traceTabValue()
 local count=0
 for i=1,6 do
  local tab=_G["CharacterFrameModeTab"..i]
  if tab and type(tab.GetScript)=="function" then
   for _,event in ipairs({"OnMouseDown","OnMouseUp"}) do
    local original=tab:GetScript(event)
    if type(original)=="function" then
     local index=i
     local eventName=event
     local function observer(self,button,...)
      traceLog("tab"..index.." "..eventName.." button="..tostring(button))
     end
     if type(tab.HookScript)=="function" then
      tab:HookScript(event,observer)
      count=count+1
     elseif type(tab.SetScript)=="function" then
      -- Preserve the original behavior, then observe its result.
      tab:SetScript(event,function(self,...)
       original(self,...)
       observer(self,...)
      end)
      count=count+1
     end
    end
   end
  end
 end
 traceWatch=CreateFrame("Frame")
 traceWatch:SetScript("OnUpdate",function(self,elapsed)
  if not traceActive then self:SetScript("OnUpdate",nil) return end
  local current=traceTabValue()
  if current~=traceLastTab then
   traceLog("tab changed "..traceLastTab.." -> "..current)
   traceLastTab=current
  end
 end)
 traceLog("started; hooks="..count..". Physically click Equipment then Skills; /profbar traceoff to stop")
end
local function traceStop()
 traceActive=false
 if traceWatch then traceWatch:SetScript("OnUpdate",nil) end
 traceLog("stopped (event observers remain inert until UI reload)")
end
-- Diagnostic: observe BEFORE and AFTER the original native tab handlers.
-- Uses reversible wrappers rather than HookScript (which only runs after).
local orderActive=false
local orderHooks={}
local function orderTab() return (_G.CharacterFrame and tostring(_G.CharacterFrame.selectedTab)) or "nil" end
local function orderStart()
 if orderActive then chat("ORDER: already active; use /profbar orderoff first") return end
 local count=0
 for i=1,6 do
  local tab=_G["CharacterFrameModeTab"..i]
  if tab and type(tab.GetScript)=="function" and type(tab.SetScript)=="function" then
   for _,event in ipairs({"OnMouseDown","OnMouseUp"}) do
    local original=tab:GetScript(event)
    if type(original)=="function" then
     local index,ename=i,event
     local wrapper=function(self,...)
      local before=orderTab()
      local ok,err=pcall(original,self,...)
      local after=orderTab()
      chat("ORDER: tab"..index.." "..ename.." "..before.." -> "..after.." original="..(ok and "OK" or "ERROR"))
      if not ok then chat("ORDER ERROR: "..tostring(err)) end
     end
     table.insert(orderHooks,{tab=tab,event=event,original=original,wrapper=wrapper})
     tab:SetScript(event,wrapper)
     count=count+1
    end
   end
  end
 end
 orderActive=true
 chat("ORDER: monitoring "..count.." handlers. Click Equipment then Skills; /profbar orderoff to restore")
end
local function orderStop()
 if not orderActive then chat("ORDER: not active") return end
 for _,h in ipairs(orderHooks) do
  if h.tab:GetScript(h.event)==h.wrapper then h.tab:SetScript(h.event,h.original) end
 end
 orderHooks={}
 orderActive=false
 chat("ORDER: stopped; original handlers restored where unchanged")
end
local function command(msg)
 msg=string.lower(msg or "")
 if msg=="" or msg=="help" or msg=="settings" then toggleSettings()
 elseif string.match(msg,"^wowhead%s+%d+$") or msg=="wowhead" then
  local id=tonumber(string.match(msg,"^wowhead%s+(%d+)$"))
  if id and id>0 and math.floor(id)==id then chat("Forever recipe lookup: https://www.wowhead.com/forever/spell="..id.." (verify this ID is a spell/recipe ID)")
  else chat("Usage: /profbar wowhead <recipe ID> (copy URL from chat)") end
 elseif msg=="debugtabs" then debugCharacterTabs()
 elseif msg=="inspectui" then inspectCharacterUI()
 elseif msg=="trace" then traceStart()
 elseif msg=="traceoff" then traceStop()
 elseif msg=="ordertrace" then orderStart()
 elseif msg=="orderoff" then orderStop()
 elseif msg=="capture" then captureRecipeSnapshot()
 elseif msg=="captures" then
  local snapshots=PBFAccountDB and PBFAccountDB.recipeCatalogs or {}
  local total=0
  for name,data in pairs(snapshots) do chat(name..": "..tostring(data.count or #(data.recipes or {})).." saved recipes");total=total+1 end
  if total==0 then chat("No saved recipes yet. Open a crafting profession to collect them automatically.") end
 elseif msg=="recipes" or msg=="finder" then toggleRecipeFinder()
 elseif msg=="catalog" then if type(PBFToggleCandidateCatalog)=="function" then PBFToggleCandidateCatalog() else chat("Client catalog is not loaded.") end
 elseif msg=="minimap" or msg=="minimap on" or msg=="minimap off" then
  if msg=="minimap on" then PBFDB.minimapHidden=false
  elseif msg=="minimap off" then PBFDB.minimapHidden=true
  else PBFDB.minimapHidden=not PBFDB.minimapHidden end
  PBFDB.showMinimap=not PBFDB.minimapHidden
  placeMinimapButton()
  if settings and settings.refresh then settings:refresh() end
  chat("Minimap icon "..(PBFDB.minimapHidden and "hidden" or "shown"))
 elseif msg=="mode compact" or msg=="mode individual" then PBFDB.mode=string.sub(msg,6);redraw();chat("Mode: "..PBFDB.mode)
 elseif msg=="weapons on" or msg=="weapons off" then PBFDB.weapons=(msg=="weapons on");scanSkills(true)
 elseif msg=="glow on" or msg=="glow off" then PBFDB.glow=(msg=="glow on")
 elseif msg=="lock" then PBFDB.locked=true;chat("Bars locked")
 elseif msg=="unlock" then PBFDB.locked=false;chat("Bars unlocked")
 elseif string.match(msg,"^barscale%s+[%d%.]+$") then
  local v=tonumber(string.match(msg,"[%d%.]+"))
  if v then PBFDB.barScale=math.max(0.5,math.min(2.5,v));redraw();chat("Bar height scale: "..PBFDB.barScale) end
 elseif string.match(msg,"^opacity%s+[%d%.]+$") or string.match(msg,"^opacity%s+bars%s+[%d%.]+$") or string.match(msg,"^opacity%s+panel%s+[%d%.]+$") then
  local target,raw=string.match(msg,"^opacity%s+(%a+)%s+([%d%.]+)$")
  if not raw then raw=string.match(msg,"^opacity%s+([%d%.]+)$") end
  local v=tonumber(raw)
  if v then
   v=math.max(target=="bars" and 0.2 or 0,math.min(1,math.floor(v*20+0.5)/20))
   if target=="bars" then PBFDB.barOpacity=v
   elseif target=="panel" then PBFDB.panelOpacity=v
   else PBFDB.barOpacity=v;PBFDB.panelOpacity=v end
   redraw();chat("Opacity updated to "..math.floor(v*100+0.5).."%")
  end
 elseif msg=="title hover" or msg=="title always" or msg=="title off" then
  PBFDB.showTitle=(msg~="title off")
  if PBFDB.showTitle then PBFDB.titleOnHover=(msg=="title hover") end
  titleVisible=nil;refreshHover();redraw();chat("Title: "..(not PBFDB.showTitle and "hidden" or (PBFDB.titleOnHover and "hover only" or "always visible")))
 elseif msg=="refresh" then scanSkills(true);scanRecipes();chat("Profession scan refreshed ("..scanSource..")")
 elseif string.match(msg,"^craft%s+[%a%s]+$") then
  local n=string.match(msg,"^craft%s+(.+)$")
  if professions[n] then activeCraftProfession=n;scanRecipes();chat("Recipe scan labeled: "..n) else chat("Unknown profession: "..tostring(n)) end
 elseif msg=="debug" then
  chat("Version 1.0.0-beta.1; scan source: "..scanSource.."; bars: "..tostring(#sortedKeys(skills)).."; locked: "..tostring(PBFDB.locked).."; mode: "..PBFDB.mode)
  chat("Recipe scan: "..recipeScanSource.."; modern recipe API="..tostring(C_TradeSkillUI and type(C_TradeSkillUI.GetAllRecipeIDs)))
  chat("GetProfessions="..tostring(type(GetProfessions)).." GetProfessionInfo="..tostring(type(GetProfessionInfo)).." C_TradeSkillUI="..tostring(type(C_TradeSkillUI)))
  chat("Weapon API: C_SkillInfo="..tostring(type(C_SkillInfo)).." GetNumSkillLines="..tostring(type(GetNumSkillLines)))
  for name,v in pairs(skills) do chat(name.." "..v.value.."/"..v.max) end
 elseif msg=="reset" then PBFDB.positions={};setPosition(panel,"panel",0,80);redraw();chat("Positions reset")
 else chat("Use /profbar to open settings or /profbar minimap") end
end
-- Register slash commands immediately so they work even if an initialization event was missed.
SLASH_PBF1="/profbar"
SLASH_PBF2="/pbf"
SlashCmdList["PBF"]=command
SLASH_PBFCATALOG1="/pbfcatalog"
SlashCmdList["PBFCATALOG"]=function() command("catalog") end
local initialized=false
local function initialize()
 if initialized then return end
 if not UnitGUID("player") then return end
 initialized=true
 defaults()
 PBFCharacterStore:Initialize(PBFAccountDB,PBFDB,{guid=UnitGUID("player"),name=UnitName("player"),realm=GetRealmName(),faction=UnitFactionGroup("player")})
 PBFCharacterStore:RepairRecipeBoundaries(PBFClientCatalog70862)
 PBFDB.recipeKnownByID=PBFCharacterStore:Get().knownByID
 if PBFSetupProfiles:ApplyStartup(PBFAccountDB,PBFDB) then defaults() end
 seedVerifiedCatalogs();loadFirstSavedProfession();createPanel();createBrowser();createBarPicker();createSettings();createMinimapButton();scanSkills(true);queueKnownSpellScan()
 chat("Loaded. Left-click minimap icon for settings; /profbar opens settings.")
end
-- Forever uses a modern client; legacy profession events may not exist.
-- Register only supported events so an unknown event cannot abort addon loading.
local events=CreateFrame("Frame")
local function safeRegister(name)
 local ok=pcall(function(self, arg1) events:RegisterEvent(name) end)
 return ok
end
safeRegister("GET_ITEM_INFO_RECEIVED")
safeRegister("ITEM_DATA_LOAD_RESULT")
safeRegister("VARIABLES_LOADED")
safeRegister("PLAYER_LOGIN")
safeRegister("SKILL_LINES_CHANGED")
safeRegister("SKILL_LINES_UPDATED")
safeRegister("SPELLS_CHANGED")
safeRegister("LEARNED_SPELL_IN_TAB")
safeRegister("NEW_RECIPE_LEARNED")
safeRegister("PLAYER_ENTERING_WORLD")
safeRegister("TRADE_SKILL_SHOW")
safeRegister("TRADE_SKILL_UPDATE")
safeRegister("CRAFT_SHOW")
safeRegister("CRAFT_UPDATE")
safeRegister("TRADE_SKILL_DATA_SOURCE_CHANGED")
safeRegister("TRADE_SKILL_LIST_UPDATE")
local itemDetailsRefreshPending=false
local function refreshLoadedReagents()
 if itemDetailsRefreshPending or not browser or not browser:IsShown() then return end
 itemDetailsRefreshPending=true
 local function refresh()
  itemDetailsRefreshPending=false
  if browser and browser:IsShown() then browser.refresh() end
 end
 if C_Timer and C_Timer.After then C_Timer.After(0.05,refresh) else refresh() end
end
events:SetScript("OnEvent",function(self,ev,itemID,success)
 local e=ev
 if e=="GET_ITEM_INFO_RECEIVED" or e=="ITEM_DATA_LOAD_RESULT" then
  if initialized and PBFRecipeLayout and PBFRecipeLayout:ItemDataReceived(itemID,success) then refreshLoadedReagents() end
 elseif e=="VARIABLES_LOADED" or e=="PLAYER_LOGIN" then initialize()
 elseif e=="SKILL_LINES_CHANGED" or e=="SKILL_LINES_UPDATED" or e=="SPELLS_CHANGED" or e=="PLAYER_ENTERING_WORLD" or e=="LEARNED_SPELL_IN_TAB" or e=="NEW_RECIPE_LEARNED" then
  if initialized then scanSkills(false);queueKnownSpellScan();if browser and browser:IsShown() then browser.refresh() end end
 elseif e=="TRADE_SKILL_SHOW" or e=="TRADE_SKILL_UPDATE" or e=="TRADE_SKILL_LIST_UPDATE" or e=="TRADE_SKILL_DATA_SOURCE_CHANGED" or e=="CRAFT_SHOW" or e=="CRAFT_UPDATE" then
  if initialized then scanSkills(false);scanRecipes() end
 end
end)

-- Low-frequency refresh covers skill changes when a client event is unavailable.
local refreshTimer=CreateFrame("Frame")
local elapsedRefresh=0
refreshTimer:SetScript("OnUpdate",function(self,elapsed)
 if not initialized then return end
 elapsedRefresh=elapsedRefresh+elapsed
 if elapsedRefresh>=3 then elapsedRefresh=0;scanSkills(false); if (ProfessionsFrame and ProfessionsFrame:IsShown()) or (TradeSkillFrame and TradeSkillFrame:IsShown()) or (CraftFrame and CraftFrame:IsShown()) then scanRecipes() end end
end)
