dofile("ProfessionBarsForever/SetupProfiles.lua")
local api=PBFSetupProfiles
local account={}
local character={displayStyle="tracker",displayFont="arial",fontCase="uppercase",barFontSize=16,
 headerFontSize=14,panelBackgroundColor={0.1,0.2,0.3},barOrder={"Mining","Cooking"},
 hiddenBars={Axes=true},positions={panel={100,200}},known={spell=true},recipeKnownByID={Cooking={[1]=true}},
 recipeSnapshots={secret=true},skills={Mining={value=80}},minimapHidden=true,width=240}
local ok,name=api:Save(account,character,"  My Setup  ")
assert(ok and name=="My Setup")
assert(account.displaySetups[name].settings.known==nil)
assert(account.displaySetups[name].settings.recipeKnownByID==nil)
assert(account.displaySetups[name].settings.recipeSnapshots==nil)
assert(account.displaySetups[name].settings.skills==nil)
character.panelBackgroundColor[1]=0.9;character.positions.panel[1]=999
assert(account.displaySetups[name].settings.panelBackgroundColor[1]==0.1)
assert(account.displaySetups[name].settings.positions.panel[1]==100)
local other={known={other=true},recipeKnownByID={FirstAid={[2]=true}},width=400}
assert(not api:ApplyStartup(account,other) and other.width==400)
assert(api:Load(account,other,name))
assert(other.width==240 and other.minimapHidden and other.displayFont=="arial")
assert(other.known.other and other.recipeKnownByID.FirstAid[2])
other.barOrder[1]="Fishing"
assert(account.displaySetups[name].settings.barOrder[1]=="Mining")
assert(api:SetShared(account,name))
local newCharacter={known={new=true}}
assert(api:ApplyStartup(account,newCharacter))
assert(newCharacter.width==240 and newCharacter.known.new)
local current={width=300,barPalette="navy"}
assert(api:Save(account,current,name))
assert(api:ApplyStartup(account,other) and other.width==300)
assert(other.panelBackgroundColor==nil and other.displayFont==nil) -- cleared for defaults to rebuild
assert(other.known.other and other.recipeKnownByID.FirstAid[2])
api:SetShared(account,nil)
other.width=200
assert(not api:ApplyStartup(account,other) and other.width==200)
assert(not api:Save(account,current," "))
assert(not api:Save(account,current,string.rep("a",41)))
assert(not api:Load(account,other,"missing"))
assert(not api:SetShared(account,"missing"))
api:Save(account,current,"A");api:Save(account,current,"Z")
local names=api:List(account);assert(names[1]=="A" and names[#names]=="Z")
api:SetShared(account,"A");assert(api:Remove(account,"A"))
assert(account.sharedDisplaySetup==nil and other.width==200)
account.sharedDisplaySetup="missing";assert(not api:ApplyStartup(account,other))
account.displaySetups.broken={version=1}
assert(not api:Load(account,other,"broken"))
print("Account-wide setup save/load, shared login, deep-copy and game-data isolation tests passed")
