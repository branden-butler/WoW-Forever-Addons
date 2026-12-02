-- Account-wide display snapshots; character/game data is deliberately excluded.
PBFSetupProfiles={}
local Profiles=PBFSetupProfiles
local keys={"mode","width","barScale","panelOpacity","barOpacity","titleOnHover","showTitle",
 "locked","hideInCombat","weapons","showGroupLabels","groupLabelScale","glow","hiddenBars","barOrder",
 "positions","showMinimap","minimapHidden","minimapAngle","displayStyle","displayFont",
 "fontColor","fontCase","barFontSize","headerFontSize","barPalette","panelBackgroundColor"}
local function copy(value)
 if type(value)~="table" then return value end
 local result={}
 for k,v in pairs(value) do result[k]=copy(v) end
 return result
end
local function setups(account)
 if type(account.displaySetups)~="table" then account.displaySetups={} end
 return account.displaySetups
end
function Profiles:List(account)
 local names={}
 for name,setup in pairs(setups(account)) do
  if type(name)=="string" and type(setup)=="table" and setup.version==1 and type(setup.settings)=="table" then
   names[#names+1]=name
  end
 end
 table.sort(names)
 return names
end
function Profiles:Save(account,character,name)
 if type(name)~="string" then return false,"Enter a setup name." end
 name=name:match("^%s*(.-)%s*$")
 if name=="" or #name>40 then return false,"Use a setup name between 1 and 40 characters." end
 local data={}
 for _,key in ipairs(keys) do data[key]=copy(character[key]) end
 setups(account)[name]={version=1,settings=data}
 return true,name
end
function Profiles:Load(account,character,name)
 local saved=setups(account)[name]
 if type(saved)~="table" or saved.version~=1 or type(saved.settings)~="table" then return false,"Select a saved setup." end
 for _,key in ipairs(keys) do character[key]=copy(saved.settings[key]) end
 return true
end
function Profiles:Remove(account,name)
 if not setups(account)[name] then return false end
 setups(account)[name]=nil
 if account.sharedDisplaySetup==name then account.sharedDisplaySetup=nil end
 return true
end
function Profiles:SetShared(account,name)
 if name==nil then account.sharedDisplaySetup=nil;return true end
 local saved=setups(account)[name]
 if type(saved)~="table" or saved.version~=1 or type(saved.settings)~="table" then return false end
 account.sharedDisplaySetup=name
 return true
end
function Profiles:ApplyStartup(account,character)
 local name=account.sharedDisplaySetup
 if type(name)~="string" then return false end
 return self:Load(account,character,name)
end
