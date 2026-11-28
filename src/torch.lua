-- Server-owned torch burn time. A torch inside a valid base burns for its native
-- IgnitionMinutes * (100 + bonus) / 100, the bonus following the base level.
-- The native value is the one first read from each torch and is never compounded;
-- a torch outside every valid base, and resetToVanilla, give it back unchanged.
return function(E)
    local T={}
    -- Where the game keeps a torch's burn time. Unverified in game: the model itself,
    -- or the torch parameter component of its actor, whichever exposes the number.
    local MODEL,COMPONENT,FIELD='PalMapObjectTorchModel','PalMapObjectTorchParameterComponent','IgnitionMinutes'
    local native,warned={}, false
    local function positive(n) return type(n)=='number' and n==n and n>0 and n<math.huge end
    local function holders(model)
        local found={}
        found[#found+1]=model
        local ok,actor=pcall(function()return model:GetActor()end)
        local class=E.objects.find('/Script/Pal.'..COMPONENT)
        if ok and E.valid(actor) and E.valid(class) then
            for _,entry in ipairs(actor:K2_GetComponentsByClass(class)) do found[#found+1]=entry:get() end
        end
        return found
    end
    local function minutes(holder)
        local ok,value=pcall(function()return holder[FIELD]end)
        return ok and positive(value) and value or nil
    end
    local function percent(base)
        if E.config.resetToVanilla then return 0 end
        local cap=E.runtime.policy(base).maxTorchBonusPercent
        if not cap or cap<=0 then return 0 end
        return E.range.torchBonus(base:GetLevel(),cap,E.runtime.levels())
    end
    local function apply(holder,name,bonus)
        local current=minutes(holder)
        if not current then return false end
        -- The first value seen is native; a value we wrote earlier is never taken for one.
        if not native[name] then native[name]=current end
        local target=native[name]*(100+bonus)/100
        if math.abs(current-target)<0.001 then return false end
        holder[FIELD]=target
        assert(math.abs(holder[FIELD]-target)<0.01,'Torch burn time write did not stick')
        return true
    end
    function T.refresh()
        if not E.valid(E.objects.find('/Script/Pal.'..MODEL)) then
            if not warned then warned=true;E.log('torch burn time: '..MODEL..' not found; torches keep native burn time') end
            return
        end
        local changed=0
        for _,model in ipairs(E.objects.all(MODEL)) do
            E.guard('torch burn time',function()
                if not E.valid(model) then return end
                local base=model:GetBaseCampModelBelongTo()
                -- Only a valid, available, non-temporary base counts; the server alone writes.
                local inside=E.valid(base) and base:IsAvailable() and not base.bTemporary
                if not E.runtime.isAuthority(inside and base or model) then return end
                local bonus=inside and percent(base) or 0
                for index,holder in ipairs(holders(model)) do
                    if apply(holder,model:GetFullName()..'#'..index,bonus) then changed=changed+1 end
                end
            end)
        end
        if changed>0 then E.log('torch burn time updated on '..changed..' torch(es)') end
    end
    return T
end
