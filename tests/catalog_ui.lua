-- Exercise the modern Catalog UI against its real filtering and selection code.
local methods={}
function methods:SetScript(k,v) self.scripts[k]=v end
function methods:SetSize(w,h) self.width=w;self.height=h end
function methods:SetText(v) self.text=v;if self.font then self.font.text=v end end
function methods:GetText() return self.text or "" end
function methods:SetFontString(font) self.font=font end
function methods:GetFontString() return self.font end
function methods:Show() self.shown=true end
function methods:Hide() self.shown=false end
function methods:IsShown() return self.shown end
function methods:SetShown(v) self.shown=v end
function methods:SetEnabled(v) self.enabled=v end
function methods:IsEnabled() return self.enabled~=false end
function methods:SetValue(v)
 local changed=self.value~=v;self.value=v
 if changed and self.scripts.OnValueChanged then self.scripts.OnValueChanged(self,v) end
end
function methods:GetValue() return self.value or 0 end
function methods:GetFrameLevel() return 1 end
function methods:SetColorTexture(...) self.color={...} end
function methods:SetBackdropColor(...) self.background={...} end
function methods:SetBackdrop(v) self.backdrop=v end
local frame
frame=function(parent)
 return setmetatable({parent=parent,shown=true,scripts={}}, {__index=function(_,k)
  if methods[k] then return methods[k] end
  if k:match("^[A-Z]") then return function() end end
 end})
end
function methods:CreateFontString() return frame(self) end
function methods:CreateTexture() return frame(self) end
function methods:GetThumbTexture() return frame(self) end
local named,all={},{}
local env={
 UIParent=frame(),UnitClass=function() return "Mage","MAGE" end,
 RAID_CLASS_COLORS={MAGE={r=0.25,g=0.78,b=0.92}},
 CreateFrame=function(kind,name,parent,template)
  assert(template~="UIPanelButtonTemplate","legacy catalog button")
  local f=frame(parent);f.kind=kind;all[#all+1]=f;if name then named[name]=f end;return f
 end,
 UIDropDownMenu_SetWidth=function() end,UIDropDownMenu_Initialize=function(f,fn) f.initialize=fn end,
 UIDropDownMenu_SetText=function(f,text) f.selection=text end,
 UIDropDownMenu_CreateInfo=function() return {} end,UIDropDownMenu_AddButton=function() end,CloseDropDownMenus=function() end,
 PBFClientCatalog70862={professions={Cooking={
  {111,1,1,"Apple",1,{10},1,10,0,true},{222,2,1,"Bread",1,{20},5,20,0,true}}},
 nameEvidenceLabels={"CLIENT"},kindLabels={"CRAFT"}}
}
local file=assert(io.open("ProfessionBarsForever/CatalogUI.lua"));local source=file:read("*a");file:close()
local chunk=assert(loadstring(source));setfenv(chunk,setmetatable(env,{__index=_G}));chunk()
env.PBFToggleCandidateCatalog()
local catalog=named.PBFCandidateCatalogWindow
assert(catalog:IsShown() and catalog.modernSettings and catalog.backdrop.edgeSize==1)
assert(catalog.classDivider.color[1]==0.25)
assert(catalog.summary.text:find("2 candidate records",1,true))
catalog.rows[2].scripts.OnClick()
assert(catalog.details.text:find("Spell ID: 222",1,true))
assert(catalog.rows[2].selectedColor)
catalog.rows[2].scripts.OnLeave(catalog.rows[2])
assert(catalog.rows[2].background[1]==0.25*0.35)
local search
for _,f in ipairs(all) do if f.kind=="EditBox" then search=f end end
search:SetText("111");search.scripts.OnTextChanged(search)
assert(catalog.summary.text:find("1 candidate records",1,true))
assert(catalog.rows[1].text:find("Apple",1,true))
env.PBFToggleCandidateCatalog();assert(not catalog:IsShown())
env.PBFToggleCandidateCatalog();assert(catalog:IsShown())
file=assert(io.open("ProfessionBarsForever/ProfessionBarsForever.lua"));local main=file:read("*a");file:close()
assert(main:find("PBFModernUI:Window(browser)",1,true))
assert(main:find("selection:SetVertexColor(accentR,accentG,accentB,0.25)",1,true))
print("Modern catalog window, class colors, filtering, selected row and details tests passed")
