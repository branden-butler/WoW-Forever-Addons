-- Exercise the actual display style registry and frame application.
local file=assert(io.open("ProfessionBarsForever/ProfessionBarsForever.lua"))
local source=file:read("*a");file:close()
local a=assert(source:find("local displayStyles=",1,true))
local b=assert(source:find("local function defaults()",a,true))
local function frame()
 local f={shown=true}
 function f:SetBackdrop(v) self.backdrop=v end
 function f:SetBackdropColor(...) self.background={...} end
 function f:SetBackdropBorderColor(...) self.border={...} end
 function f:SetShadowColor(...) self.shadow={...} end
 function f:SetShadowOffset(...) self.shadowOffset={...} end
 function f:SetFont(...) self.font={...};return true end
 function f:ClearAllPoints() end
 function f:SetPoint(...) end
 function f:SetTextColor(...) self.textColor={...} end
 function f:SetShown(v) self.shown=v end
 function f:IsShown() return self.shown end
 function f:SetAlpha(v) self.alpha=v end
 return f
end
local panel,title=frame(),frame()
panel.titleAccent=frame()
local env=setmetatable({panel=panel,titleText=title,PBFDB={displayStyle="classic",panelOpacity=0.5,showTitle=true}},{__index=_G})
local chunk=assert(loadstring(source:sub(a,b-1).."\nreturn {current=currentDisplayStyle,apply=applyDisplayStyle,border=restoreBarBorder,font=applyDisplayFont,text=displayText,barColor=displayBarColor,texture=applyProfessionTexture,background=panelBackgroundColor,chooseBackground=choosePanelBackground}"))
setfenv(chunk,env);local api=chunk()
api.apply()
assert(panel.backdrop.edgeSize==12 and panel.background[4]==0.45)
assert(not panel.titleAccent.shown)
local originalTexture=api.current().barTexture
env.PBFDB.displayStyle="tracker";api.apply()
assert(panel.backdrop.edgeSize==1 and panel.background[4]==0.425)
assert(api.current().barTexture~=originalTexture and api.current().uppercase)
assert(panel.titleAccent.shown and panel.titleAccent.alpha==0.5)
local bar=frame();api.border(bar)
assert(bar.border[1]==0.24)
-- Title-off and hover-hidden title must also hide the accent.
env.PBFDB.showTitle=false;api.apply();assert(not panel.titleAccent.shown)
env.PBFDB.showTitle=true;title.shown=false;api.apply();assert(not panel.titleAccent.shown)
title.shown=true;api.apply();assert(panel.titleAccent.shown)
-- Switching back restores Classic, including the flash-reset border.
env.PBFDB.displayStyle="classic";api.apply();api.border(bar)
assert(bar.border[1]==0.55 and api.current().barTexture==originalTexture)
assert(panel.backdrop.edgeSize==12 and not panel.titleAccent.shown)
env.PBFDB.displayStyle="unknown";assert(api.current().name=="Classic")
-- Appearance changes do not rewrite unrelated character preferences.
env.PBFDB.barOrder={"Mining","Alchemy"};env.PBFDB.showTitle=false;env.PBFDB.width=180
env.PBFDB.displayStyle="tracker";api.apply()
assert(env.PBFDB.barOrder[1]=="Mining" and env.PBFDB.width==180 and env.PBFDB.showTitle==false)
print("Display style switching, title accent, opacity and border restoration tests passed")

env.PBFDB.barFontSize=16;env.PBFDB.headerFontSize=20
env.PBFDB.displayFont="morpheus";env.PBFDB.fontColor="gold";env.PBFDB.fontCase="uppercase"
api.font(bar,16,{1,1,1});api.apply()
assert(bar.font[1]=="Fonts\\MORPHEUS.TTF" and bar.font[2]==16)
assert(title.font[2]==20 and bar.textColor[2]==0.82)
assert(api.text("First Aid",false)=="FIRST AID")
env.PBFDB.fontCase="normal";assert(api.text("First Aid",true)=="First Aid")
env.PBFDB.fontCase="style";assert(api.text("First Aid",true)=="FIRST AID")
assert(api.text("First Aid",false)=="First Aid")
env.PBFDB.displayFont="default";env.PBFDB.fontColor="white";api.font(bar,12,{0,0,0})
assert(bar.textColor[1]==1 and bar.textColor[2]==1 and bar.font[2]==12)
print("Blizzard fonts, color presets, independent sizing and capitalization tests passed")

local base={0.7,0.8,0.9}
env.PBFDB.displayStyle="tracker";env.PBFDB.barPalette=nil
local dark=api.barColor(base)
assert(dark[1]<base[1] and dark[2]<base[2] and dark[3]<base[3])
env.PBFDB.displayStyle="classic";assert(api.barColor(base)==base)
env.PBFDB.barPalette="dark";assert(api.barColor(base)[3]==0.9*0.38)
env.PBFDB.barPalette="navy";local navy=api.barColor(base)
assert(navy[1]==0.08 and navy[3]==0.34)
env.PBFDB.barPalette="profession";assert(api.barColor(base)==base)
env.PBFDB.fontColor="ivory";api.font(bar,12,{1,1,1})
assert(bar.textColor[1]==1 and bar.textColor[3]==0.82)
assert(bar.shadow[4]==1 and bar.shadowOffset[1]==1 and bar.shadowOffset[2]==-1)
print("Darker bar palettes and high-contrast text shadow tests passed")

local fill={SetAtlas=function(self,atlas) self.atlas=atlas end,
 SetTexCoord=function(self,...) self.coords={...} end,
 SetVertexColor=function(self,...) self.color={...} end}
env.PBFDB.barPalette="textures"
env.C_Texture={GetAtlasInfo=function(atlas)
 if atlas=="Skillbar_Fill_Flipbook_Leatherworking" then
  return {height=1020,leftTexCoord=0.2,rightTexCoord=0.8,topTexCoord=0.1,bottomTexCoord=0.9}
 end
end}
assert(api.texture(fill,"Leatherworking"))
assert(fill.atlas=="Skillbar_Fill_Flipbook_Leatherworking")
assert(math.abs(fill.coords[2]-0.5)<0.00001)
assert(math.abs(fill.coords[4]-(0.1+0.8/30))<0.00001)
assert(fill.color[1]==0.75)
assert(not api.texture(fill,"Axes"))
assert(api.barColor(base)[1]==base[1]*0.38)
env.C_Texture.GetAtlasInfo=function() error("unavailable") end
assert(not api.texture(fill,"Skinning"))
env.PBFDB.barPalette="profession";assert(not api.texture(fill,"Leatherworking"))
print("Native profession atlas cropping and unavailable-artwork fallback tests passed")

-- A custom panel color preserves opacity; cancel restores a custom or style-derived color.
env.PBFDB.displayStyle="tracker";env.PBFDB.panelOpacity=0.4
env.PBFDB.panelBackgroundColor={0.2,0.3,0.6}
api.apply()
assert(panel.background[1]==0.2 and panel.background[3]==0.6)
assert(panel.background[4]==0.85*0.4)
assert(panel.backdrop.bgFile=="Interface\\Buttons\\WHITE8X8")
local changed=0
env.ColorPickerFrame={
 IsShown=function() return false end,
 SetupColorPickerAndShow=function(self,info) self.info=info end,
 GetColorRGB=function() return 0.8,0.4,0.1 end
}
assert(api.chooseBackground(function() changed=changed+1 end))
assert(env.ColorPickerFrame.info.hasOpacity==false)
env.ColorPickerFrame.info.swatchFunc()
assert(env.PBFDB.panelBackgroundColor[1]==0.8 and changed==1)
env.ColorPickerFrame.info.cancelFunc()
assert(env.PBFDB.panelBackgroundColor[1]==0.2 and changed==2)
env.PBFDB.panelBackgroundColor=nil
api.chooseBackground(function() end)
env.ColorPickerFrame.info.swatchFunc()
env.ColorPickerFrame.info.cancelFunc()
assert(env.PBFDB.panelBackgroundColor==nil)
local c,custom=api.background();assert(not custom and c[1]==0.07)
env.PBFDB.panelBackgroundColor={0/0,0,0}
c,custom=api.background();assert(not custom)
env.PBFDB.panelBackgroundColor={2,0,0}
c,custom=api.background();assert(not custom)
env.ColorPickerFrame=nil
assert(not api.chooseBackground(function() end))
print("Panel color picker, cancel, style reset and opacity preservation tests passed")
