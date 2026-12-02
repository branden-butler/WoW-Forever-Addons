-- Exercise production scan, ordering, title layout, and picker callbacks.
local file=assert(io.open("ProfessionBarsForever/ProfessionBarsForever.lua"))
local source=file:read("*a");file:close()
local function section(first,last)
 local a=assert(source:find(first,1,true));local b=assert(source:find(last,a,true))
 return source:sub(a,b-1)
end
local function run(code,env)
 local chunk=assert(loadstring(code));setfenv(chunk,setmetatable(env,{__index=_G}));return chunk()
end
local env={professions={Alchemy=true,Cooking=true},PBFDB={weapons=false,hiddenBars={},barOrder={}},
 GetProfessions=function() return 1 end,
 GetProfessionInfo=function() return "Alchemy",nil,100,150 end,
 C_SkillInfo={GetNumSkillLines=function() return 2 end,GetSkillLineInfo=function(i)
  if i==1 then return {name="Class Skills",isHeader=true,rank=0,maxRank=0} end
  return {name="Lockpicking",rank=90,maxRank=150}
 end}}
local collect=run(section("local function collectProfessions()","local function scanSkills(initial)").."\nreturn collectProfessions",env)
local found=collect()
assert(found.Alchemy and found.Lockpicking.value==90 and found.Lockpicking.kind=="profession")
-- No weapon toggle dependency and no invented lockpicking skill on non-rogues.
env.C_SkillInfo.GetSkillLineInfo=function() return nil end
assert(not collect().Lockpicking)
env.C_SkillInfo.GetSkillLineInfoByID=function(id)
 assert(id==633);return {name="Lockpicking",rank=0,maxRank=100}
end
assert(collect().Lockpicking.value==0)
env.C_SkillInfo=nil
env.GetNumSkillLines=function() return 1 end
env.GetSkillLineInfo=function() return "Lockpicking",false,false,75,0,0,125 end
assert(collect().Lockpicking.value==75)
env.GetProfessions=nil;env.GetProfessionInfo=nil
assert(collect().Lockpicking.max==125)
env.GetSkillLineInfo=function() error("not loaded") end
assert(not collect().Lockpicking)
-- Per-character ranks, hidden bars, boundary moves and absent skills.
env.skills={Alchemy={kind="profession"},Mining={kind="profession"},
 Cooking={kind="profession"},Fishing={kind="profession"},Lockpicking={kind="profession"},Axes={kind="weapon"}}
local order=run(section("local secondaryProfessions=","local function ensureGroupHeaders()")..
 "\nreturn {list=orderedVisibleSkills,move=moveSkill}",env)
assert(#order.list()==5 and #order.list(true)==6)
assert(order.list()[5].name=="Lockpicking" and order.list()[5].group==2)
assert(order.move("Lockpicking",-1))
assert(order.list()[4].name=="Lockpicking")
assert(not order.move("Cooking",-1)) -- cannot cross primary/secondary boundary
env.PBFDB.hiddenBars.Fishing=true
assert(#order.list()==4)
assert(order.move("Lockpicking",1)) -- moves past hidden Fishing
assert(env.PBFDB.hiddenBars.Fishing)
env.PBFDB.barOrder[#env.PBFDB.barOrder+1]="Enchanting"
assert(order.move("Mining",-1))
assert(env.PBFDB.barOrder[#env.PBFDB.barOrder]=="Enchanting")
local saved=env.PBFDB
env.PBFDB={weapons=false,hiddenBars={},barOrder={}}
assert(order.list()[1].name=="Alchemy")
env.PBFDB=saved
assert(order.list()[1].name=="Mining")
-- Title-off and hover-only modes relayout immediately; fixed title is width bounded.
local text={shown=true}
function text:Show() self.shown=true end
function text:Hide() self.shown=false end
local titleEnv={titleText=text,panel={},currentDisplayStyle=function() return {} end,PBFDB={showTitle=false,titleOnHover=true}}
local title=run(section("local titleVisible = nil","local function refreshHover()")..
 "\nreturn updateTitleVisibility",titleEnv)
title(true);assert(not text.shown)
titleEnv.PBFDB.showTitle=true;title(false);assert(not text.shown)
title(true);assert(text.shown)
titleEnv.PBFDB.titleOnHover=false;title(false);assert(text.shown)
assert(source:find('titleText:SetPoint("TOPRIGHT",panel,"TOPRIGHT",-10,-8)',1,true))
assert(not source:find('ProfessionBars Forever  |  ',1,true))
print("Panel title, Lockpicking, and per-character ordering tests passed")

-- Class crafting skills are visible with weapon bars disabled and use all profession slots.
env.professions.Poisons=true;env.professions.Comprehension=true
env.PBFDB.weapons=false
env.GetProfessions=function() return 1,nil,nil,nil,nil,nil,7,8 end
env.GetProfessionInfo=function(index)
 if index==7 then return "Poisons",nil,25,150,3,0,40 end
 if index==8 then return "Comprehension",nil,15,75,1,0,9999 end
 return "Alchemy",nil,100,150
end
env.GetNumSkillLines=nil;env.GetSkillLineInfo=nil
local all=collect()
assert(all.Poisons.value==25 and all.Poisons.skillLineID==40)
assert(all.Comprehension.value==15 and all.Comprehension.skillLineID==9999)
env.skills=all
local rows=order.list()
for _,entry in ipairs(rows) do
 if entry.name=="Poisons" or entry.name=="Comprehension" then assert(entry.group==2) end
end
env.GetProfessions=function() return 1 end
env.C_SkillInfo={GetNumSkillLines=function() return 3 end,GetSkillLineInfo=function(i)
 if i==1 then return {name="Poisons",rank=50,maxRank=150,skillID=40} end
 if i==2 then return {name="Comprehension",rank=20,maxRank=75,skillID=9999} end
 return {name="Arcane",rank=100,maxRank=150}
end}
all=collect()
assert(all.Poisons and all.Comprehension and not all.Arcane)
env.C_SkillInfo.GetNumSkillLines=nil
env.C_SkillInfo.GetSkillLineInfoByID=function(id)
 if id==40 then return {name="Poisons",rank=0,maxRank=75} end
end
assert(collect().Poisons.value==0)
env.C_SkillInfo=nil
assert(not collect().Poisons and not collect().Comprehension)
env.GetNumSkillLines=function() return 1 end
env.GetSkillLineInfo=function() return "Poisons",false,false,60,0,0,150 end
assert(collect().Poisons.value==60)
print("Poisons, Comprehension, expanded profession slots and class skill filtering tests passed")
