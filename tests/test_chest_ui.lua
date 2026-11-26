local root=assert(arg[1])
local make=dofile(root..'src/chest_ui.lua')
local created,writes,logs,errors,capacityReads,visibilityWrites=0,0,{},{},0,0
local failAttach=false
local function copy(v)
    if type(v)~='table' then return v end
    local result={};for k,x in pairs(v) do result[k]=copy(x) end;return result
end
local function slot(parent,child)
    local s={parent=parent,child=child,Padding={Left=0,Top=0,Right=0,Bottom=0},HorizontalAlignment=0,VerticalAlignment=0}
    for _,name in ipairs({'Padding','HorizontalAlignment','VerticalAlignment','Size','Anchors','Alignment','Position','AutoSize'}) do
        s['Set'..name]=function(self,value) self[name]=copy(value) end
    end
    return s
end
local function widget(name,class)
    local w={name=name,class=class,alive=true,children={},visibility=4}
    function w:IsValid() return self.alive end
    function w:GetFullName() return self.name end
    function w:IsA(c) return self.class==c end
    function w:GetParent() return self.parent end
    function w:RemoveFromParent()
        if self.parent then
            for i,c in ipairs(self.parent.children) do if c==self then table.remove(self.parent.children,i);break end end
        end
        self.parent=nil
    end
    function w:AddChild(child)
        if failAttach and self.class=='/Script/UMG.CanvasPanel' then error('simulated attach failure') end
        child:RemoveFromParent();child.parent=self;self.children[#self.children+1]=child
        child.Slot=slot(self,child);return child.Slot
    end
    w.AddChildToOverlay=w.AddChild;w.AddChildToCanvas=w.AddChild
    function w:SetFont(font) self.Font=copy(font) end
    function w:SetText(value) self.text=value;writes=writes+1 end
    function w:SetVisibility(value) self.visibility=value;visibilityWrites=visibilityWrites+1 end
    function w:ForceLayoutPrepass() end
    -- Slate reports zero for a Collapsed widget; text is about 5.5 units a character.
    function w:GetDesiredSize()
        if self.visibility==1 then return {X=0,Y=0} end
        if self.desiredX then return {X=self.desiredX,Y=20} end
        if self.text then return {X=utf8.len(self.text)*5.5,Y=15} end
        return {X=0,Y=0}
    end
    for _,field in ipairs({'ColorAndOpacity','ShadowColorAndOpacity','ShadowOffset'}) do
        w['Set'..field]=function(self,value) self[field]=copy(value) end
    end
    return w
end
FName=function(v) return v end;FText=function(v) return v end
StaticConstructObject=function(class,_,name) created=created+1;return widget('Created'..created..'.'..name,class) end
local function container(number,total)
    local c=widget('Container'..number,'container');c.total=total
    function c:Num() return self.total end
    function c:GetId() return {ID={A=number,B=0,C=0,D=0}} end
    return c
end
local function chest(name,native,total)
    local screen=widget(name,'screen');screen.active=true
    function screen:IsActivated() return self.active end
    local view=widget(name..'.View','view');screen.WBP_IngameMenu_Chest=view
    view.WidgetTree={};view.TargetContainer=container(1,total);view['Display Slot Num Default']=-1
    screen.TargetContainerId=view.TargetContainer:GetId()
    local component=widget(name..'.Parameter','native');component.SlotNum=native
    local actor=widget(name..'.Actor','actor')
    function actor:K2_GetComponentsByClass()
        capacityReads=capacityReads+1;return {{get=function() return component end}}
    end
    local model=widget(name..'.Model','model')
    function model:GetActor() return actor end
    local param=widget(name..'.Param','param');param.MapObjectConcreteModel=model
    function screen:GetParam() return param end
    local overlay=widget(name..'.Overlay','/Script/UMG.Overlay')
    local grid=widget(name..'.Grid','grid');grid.isGrid=true
    overlay:AddChild(grid):SetPadding({Left=0,Top=-5,Right=0,Bottom=-20})
    view.WBP_PalItemScrollList=grid
    -- Native header: the title in a SizeBox on a canvas, beside the buttons.
    local header=widget(name..'.Header','/Script/UMG.CanvasPanel')
    local box=widget(name..'.TitleBox','/Script/UMG.SizeBox');header:AddChild(box)
    view.Text_TargetContainerName=widget(name..'.Title','text');box:AddChild(view.Text_TargetContainerName)
    view.Text_TargetContainerName.Font={Size=20,TypefaceFontName='Regular'}
    view.Text_TargetContainerName.desiredX=138 -- "Refined Metal Chest"
    view.Text_TargetContainerName.ShadowOffset={X=1,Y=1}
    view.Text_TargetContainerName.ShadowColorAndOpacity={R=0,G=0,B=0,A=1}
    return screen,view,overlay,grid,header
end
local screens,tracked,scans={},nil,0
local culture='en'
local texts=dofile(root..'src/texts.lua')
local guildSettings=widget('GameSettings','settings');guildSettings.GuildChestSlotNum=54
local nativeClass=widget('ChestParameters','class')
local utility={GetGameSetting=function() return guildSettings end}
local E={valid=function(o) return o and o:IsValid() end,texts=function() return texts.get(culture) end,
    log=function(s) logs[#logs+1]=s end,guard=function(_,fn) local ok,err=pcall(fn);if not ok then errors[#errors+1]=err end;return ok end,
    objects={find=function(s)
        if s=='/Script/Pal.PalMapObjectItemChestParameterComponent' then return nativeClass end
        if s=='/Script/Pal.Default__PalUtility' then return utility end
        return s
    end,all=function(name) assert(name=='WBP_ItemChest_C');scans=scans+1;return screens end,
        tracked=function(name) assert(name=='WBP_ItemChest_C');return tracked end}}
local C=make(E)
C.check();assert(scans==0,'frequent observer cannot start discovery')
local screen,view,overlay,grid,header=chest('Chest',24,34)
screens={screen};C.refresh();tracked=screens
assert(#errors==0,table.concat(errors,';'))
assert(created==1 and #header.children==2,'one label joins the header canvas')
local label=header.children[2]
assert(label.text=='+10 slots' and label.Font.Size==15 and view.Text_TargetContainerName.Font.Size==20)
assert(label.Slot.Position.X==333 and label.Slot.Alignment.X==1 and label.Slot.Anchors.Minimum.Y==0.5 and label.Slot.AutoSize==true,
    'label ends before the native buttons, on the title line')
assert(grid:GetParent()==overlay and #overlay.children==1 and grid.Slot.Padding.Top==-5 and grid.Slot.Padding.Bottom==-20,
    'the item grid keeps its native parent and slot: the label does not push it')
for _=1,100 do C.check() end
assert(created==1 and writes==1 and scans==1,'stable open chest never repaints, rebuilds or globally scans')
assert(capacityReads==1,'native actor parameters are read once per opened container')
view.TargetContainer.total=39;C.check()
assert(label.text=='+15 slots','retained overflow uses actual slots, not a policy estimate')
culture='fr';C.check();assert(label.text=='+15 emplacements')
screen.active=false;C.check();assert(label.visibility==1)
local hiddenWrites=visibilityWrites
for _=1,100 do C.check() end
assert(visibilityWrites==hiddenWrites,'closed chest makes no further visibility writes')
screen.active=true;C.check();assert(label.visibility==4 and created==1,'reopen reuses the label')
-- New target with a still-old container must not show stale counts.
screen.TargetContainerId={ID={A=2,B=0,C=0,D=0}};C.check();assert(label.visibility==1)
view.TargetContainer=container(2,64);view.TargetContainer.bIsGuildChestContainer=true;C.check()
assert(label.text=='+10 emplacements' and label.visibility==4,'Guild Chest uses its native size once')
for i,value in ipairs({0,-1,1.5,math.huge,'54'}) do
    guildSettings.GuildChestSlotNum=value
    view.TargetContainer=container(10+i,64);view.TargetContainer.bIsGuildChestContainer=true
    screen.TargetContainerId=view.TargetContainer:GetId()
    C.check();assert(label.visibility==1)
end
guildSettings.GuildChestSlotNum=54;view.TargetContainer.total=54;C.check();assert(label.visibility==1,'no extra slots hides the annotation')
view.TargetContainer.total=53;C.check();assert(label.visibility==1,'incoherent shrink is not a negative bonus')
view.TargetContainer.total=64;C.check()
local beforeDestroyed=writes
screen.alive=false;C.check();assert(label.visibility==1 and writes==beforeDestroyed,'destroyed screen is forgotten')
local failed,fview,fparent,fgrid,fheader=chest('Failed',10,20)
screens={failed};failAttach=true;C.refresh()
assert(#errors==1 and #fheader.children==1 and fgrid:GetParent()==fparent and fgrid.Slot.Padding.Top==-5,
    'attachment failure leaves the header and the grid as they were')
failAttach=false;C.refresh();assert(#fheader.children==2 and fheader.children[2].text=='+10 emplacements','later attempt can recover')
local orphan=chest('Orphan',10,20);orphan.WBP_IngameMenu_Chest.Text_TargetContainerName:GetParent():RemoveFromParent()
screens={orphan};C.refresh();assert(#errors==2 and errors[2]:find('Unexpected chest header',1,true),'an unknown header layout is reported, not guessed')
assert(view.TargetContainer.total==64,'presentation never changes capacity')
local refined=chest('Refined',40,50)
local native,bonus=C.values(refined)
assert(native==40 and bonus==10,'native Refined Metal Chest regression: UI default -1, parameter40, actual50')
local function logged(text) for _,line in ipairs(logs) do if line==text then return true end end end
assert(logged('chest capacity label: 24 + 10 slots (title 138, label 50)'),'the first label logs both measured widths')
-- A long translated name (Portuguese wall shelf, about 290 units) would run under the label.
local shelf,sview,_,_,sheader=chest('Shelf',10,19)
sview.Text_TargetContainerName.desiredX=290
screens={shelf};tracked=screens;C.refresh()
local slabel=sheader.children[2]
assert(slabel.visibility==1 and slabel.text=='+9 emplacements','a label that would touch the name stays hidden')
assert(logged('chest capacity label hidden: title 290 + label 83 wider than 317'))
local quietText,quietVisibility=writes,visibilityWrites
for _=1,100 do C.check() end
assert(writes==quietText and visibilityWrites==quietVisibility,'a hidden long-name label is not measured again while open')
-- Same count, other chest with a short name: measured again, while Hidden rather than Collapsed.
sview.TargetContainer=container(30,19);shelf.TargetContainerId=sview.TargetContainer:GetId()
sview.Text_TargetContainerName.desiredX=138;C.check()
assert(slabel.visibility==4 and logged('chest capacity label: 10 + 9 slots (title 138, label 83)'),
    'switching chests remeasures even when the count is unchanged')
-- Slate has not laid the title out yet: keep the approved label rather than lose it.
sview.TargetContainer=container(31,19);shelf.TargetContainerId=sview.TargetContainer:GetId()
sview.Text_TargetContainerName.desiredX=0;C.check()
assert(slabel.visibility==4 and logged('chest capacity label: 10 + 9 slots (width unmeasured)'))
print('PASS: extra count before the native buttons, grid untouched, long names hidden, Guild Chest, late replication, overflow, no idle writes/scans, cleanup and failed attach')
