-- The torch burn-time bonus on a fake game: no save, no game files.
local root=assert(arg[1],'pass mod root with trailing slash')
local Range=dofile(root..'src/range.lua')
local errors,logs={}, {}
local serial=0
local function obj(name,t)
    serial=serial+1;t=t or {};t.alive=true;t.name=name..serial
    function t:IsValid()return self.alive end
    function t:GetFullName()return self.name end
    function t:IsAvailable()return self.available~=false end
    return t
end
local function base(level,extra)
    local b=obj('base',{level=level,authority=true})
    function b:GetLevel()return self.level end
    for k,v in pairs(extra or {}) do b[k]=v end
    return b
end
local function torch(owner,minutes,viaComponent)
    local component=obj('component',{IgnitionMinutes=minutes})
    local actor=obj('actor')
    function actor:K2_GetComponentsByClass(class)
        return viaComponent and class.isTorchComponent and {{get=function()return component end}} or {}
    end
    local model=obj('torch',{owner=owner,IgnitionMinutes=not viaComponent and minutes or nil})
    function model:GetBaseCampModelBelongTo()return self.owner end
    function model:GetActor()return actor end
    return model,component
end
local classes={['/Script/Pal.PalMapObjectTorchModel']=obj('torchclass'),
    ['/Script/Pal.PalMapObjectTorchParameterComponent']=obj('compclass',{isTorchComponent=true})}
local lists={}
local E={range=Range,config={resetToVanilla=false}}
E.valid=function(o)return o and o:IsValid()end
E.guard=function(_,fn)local ok,err=pcall(fn);if not ok then errors[#errors+1]=err end;return ok end
E.log=function(m)logs[#logs+1]=m end
local cap=350
E.runtime={isAuthority=function(b)return b.authority~=false end,levels=function()return 35 end,
    policy=function()return {maxTorchBonusPercent=cap} end}
E.objects={find=function(path)return classes[path] end,all=function(name)return lists[name] or {} end}
local function new()return dofile(root..'src/torch.lua')(E)end
local T=new()

-- Level 34 of 35 at the default cap: +340%, so 240 minutes become 1056.
local b34,b1=base(34),base(1)
local a=torch(b34,240)
local c,comp=torch(b1,240,true)
local outside=torch(nil,240)
local temp=torch(base(10,{bTemporary=true}),240)
local gone=torch(base(10,{available=false}),240)
lists.PalMapObjectTorchModel={a,c,outside,temp,gone}
T.refresh()
assert(#errors==0,table.concat(errors,'\n'))
assert(a.IgnitionMinutes==240*4.4,'level 34: +340%')
assert(comp.IgnitionMinutes==240*(100+Range.torchBonus(1,350,35))/100,'level 1 through the actor component: +10%')
assert(comp.IgnitionMinutes==264)
assert(outside.IgnitionMinutes==240 and temp.IgnitionMinutes==240 and gone.IgnitionMinutes==240,
    'torches outside a valid, available, non-temporary base keep native burn time')

-- A level-up recomputes from the native value, never from the written one.
b34.level=35;T.refresh()
assert(a.IgnitionMinutes==240*4.5,'last level: x4.5')
b34.level=34;T.refresh();assert(a.IgnitionMinutes==240*4.4)
local before=#logs;T.refresh();assert(#logs==before,'a stable torch is not rewritten or logged again')

-- A client never writes; a restart of the mod keeps the written value as native only for new objects.
local clientBase=base(34,{authority=false})
local d=torch(clientBase,240);lists.PalMapObjectTorchModel={d}
T.refresh();assert(d.IgnitionMinutes==240,'only the server changes burn time')

-- A torch that leaves its base goes back to native.
lists.PalMapObjectTorchModel={a};a.owner=nil;T.refresh()
assert(a.IgnitionMinutes==240,'a torch outside every base gets native burn time back')
a.owner=b34;T.refresh();assert(a.IgnitionMinutes==240*4.4)

-- Cap 0 switches the bonus off and gives native time back.
cap=0;T.refresh();assert(a.IgnitionMinutes==240,'cap 0 = native')
cap=350;T.refresh();assert(a.IgnitionMinutes==240*4.4)
E.config.resetToVanilla=true;T.refresh();assert(a.IgnitionMinutes==240,'resetToVanilla = native')
E.config.resetToVanilla=false;T.refresh();assert(a.IgnitionMinutes==240*4.4)

-- A write that does not stick is reported, not trusted.
local stuck=torch(b34,nil)
setmetatable(stuck,{__index=function(_,k)if k=='IgnitionMinutes' then return 240 end end,__newindex=function(t,k,v)
    if k~='IgnitionMinutes' then rawset(t,k,v) end end})
lists.PalMapObjectTorchModel={stuck};T.refresh()
assert(#errors==1 and errors[1]:find('did not stick',1,true),'a lost write is an error')

-- No torch class in this build: native burn time, one line in the log.
errors={};logs={}
classes['/Script/Pal.PalMapObjectTorchModel']=nil
lists.PalMapObjectTorchModel={a};T=new()
T.refresh();T.refresh()
assert(#errors==0 and #logs==1 and logs[1]:find('not found',1,true))
print('torch ok')
