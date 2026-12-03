-- Exercise the actual native profession click handler.
local file=assert(io.open("ProfessionBarsForever/ProfessionBarsForever.lua"))
local source=file:read("*a");file:close()
local first=assert(source:find("local function openNativeProfession(name)",1,true))
local last=assert(source:find("local function createBar(key)",first,true))
local calls,books={},0
local env=setmetatable({
 skills={},weaponNames={},
 C_TradeSkillUI={
  GetProfessionSkillLineID=function(enum)
   calls[#calls+1]={"resolve",enum}
   return ({[0]=129,[3]=171,[4]=182,[5]=185,[6]=186,[10]=356,[11]=393})[enum]
  end,
  OpenTradeSkill=function(id) calls[#calls+1]={"open",id} end
 },
 ToggleProfessionsBook=function() books=books+1 end,
 chat=function() end
},{__index=_G})
local chunk=assert(loadstring("local activeCraftProfession\n"..source:sub(first,last-1)..
 "\nreturn {open=openNativeProfession,active=function() return activeCraftProfession end}"))
setfenv(chunk,env);local api=chunk()
-- Simulate another profession selected first, then click Mining.
api.open("Alchemy");assert(calls[#calls][2]==171)
api.open("Mining")
assert(calls[#calls-1][1]=="resolve" and calls[#calls-1][2]==6)
assert(calls[#calls][1]=="open" and calls[#calls][2]==186)
assert(books==0 and api.active()=="Mining")
api.open("Cooking");assert(calls[#calls][2]==185)
api.open("First Aid");assert(calls[#calls][2]==129)
-- Gathering tabs must select their own profession after another tab was opened.
api.open("Alchemy");api.open("Herbalism");assert(calls[#calls][2]==182 and books==0)
api.open("Cooking");api.open("Skinning");assert(calls[#calls][2]==393 and books==0)
assert(api.active()=="Skinning")
api.open("Alchemy");api.open("Fishing");assert(calls[#calls][2]==356 and books==0)
assert(api.active()=="Fishing")
env.C_TradeSkillUI.OpenTradeSkill=function() error("not available") end
api.open("Mining");assert(books==1)
api.open("Fishing");assert(books==2)
api.open("Skinning");assert(books==3)
env.C_TradeSkillUI=nil
api.open("Mining");assert(books==4)
api.open("Herbalism");assert(books==5)
print("Mining native window selection and other profession click regression tests passed")
