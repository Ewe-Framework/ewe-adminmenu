local core = exports['ewe-core']
local limits = {}
local types = { automobile=true, bike=true, boat=true, heli=true, plane=true, trailer=true, submarine=true }

local function hasOtherPlayers(src,vehicle)
    for _,id in ipairs(GetPlayers()) do
        local other = tonumber(id)
        if other ~= src then
            local ped = GetPlayerPed(other)
            if ped ~= 0 and GetVehiclePedIsIn(ped,false) == vehicle then return true end
        end
    end
    return false
end

local function deleteVehicle(src,d)
    if not core:HasPermission(src,'DeleteVehicle') then return 'DENIED' end
    if type(d.net) ~= 'number' or not math.tointeger(d.net) or d.net <= 0 or d.net > 65535
        or type(d.model) ~= 'number' or not math.tointeger(d.model) then
        return 'DELETE_MISSING'
    end
    local ped = GetPlayerPed(src)
    local vehicle = NetworkGetEntityFromNetworkId(d.net)
    if ped == 0 or vehicle == 0 or not DoesEntityExist(vehicle) or GetEntityType(vehicle) ~= 2
        or GetEntityRoutingBucket(vehicle) ~= GetPlayerRoutingBucket(src)
        or (GetEntityModel(vehicle) & 0xffffffff) ~= (d.model & 0xffffffff)
        or core:GetVehiclePlate(vehicle) ~= d.plate then
        return 'DELETE_MISSING'
    end
    local current = GetVehiclePedIsIn(ped,false)
    if current == 0 then
        if #(GetEntityCoords(ped)-GetEntityCoords(vehicle)) > Config.DeleteVehicleRange then
            return 'DELETE_MISSING'
        end
    elseif current ~= vehicle or GetPedInVehicleSeat(vehicle,-1) ~= ped then
        return 'DELETE_OCCUPIED'
    end
    local ok,err=core:DeleteVehicle(vehicle,ped)
    if not ok then return err end
    return 'deleted'
end

local function spawn(src,d,limit)
    if not core:HasPermission(src,'SpawnVehicle') then return 'DENIED' end
    if d.replace == true and not core:HasPermission(src,'DeleteVehicle') then return 'DENIED' end
    if type(d.model) ~= 'string' or #d.model > 64 or not d.model:match('^[%w_%-]+$')
        or not types[d.kind] then return 'INVALID_MODEL' end
    if limit.spawn and limit.spawn > GetGameTimer() then return 'COOLDOWN' end
    local ped = GetPlayerPed(src)
    if ped == 0 then return 'SPAWN_FAILED' end
    local previous = d.replace == true and GetVehiclePedIsIn(ped,false) or 0
    if previous ~= 0 and (GetPedInVehicleSeat(previous,-1) ~= ped or hasOtherPlayers(src,previous)) then
        return 'REPLACE_DRIVER'
    end
    limit.spawn = GetGameTimer()+Config.SpawnCooldown
    limit.replacement = nil
    local pos,h = GetEntityCoords(ped),GetEntityHeading(ped)
    local angle = math.rad(h)
    local vehicle,net=core:SpawnVehicle(d.model,d.kind,
        vector3(pos.x-5*math.sin(angle),pos.y+5*math.cos(angle),pos.z+0.5),h,GetPlayerRoutingBucket(src))
    if not vehicle then return 'SPAWN_FAILED' end
    if previous ~= 0 then
        limit.replacement = {
            previous=previous, originalNet=NetworkGetNetworkIdFromEntity(previous),
            vehicle=vehicle, net=net, enter=d.enter==true, expires=GetGameTimer()+7000
        }
    end
    return 'vehicle',{net=net,enter=d.enter==true,replace=previous~=0}
end

local frozen, flying = {}, {}

-- Owner accounts remain protected from non-owners, including during self-service.
local function canTarget(src,targetRole)
    return targetRole ~= 'owner' or core:GetRole(src) == 'owner'
end

local function canFreeze(src,target)
    return core:HasPermission(src,'FreezePlayer') and core:GetCharacter(target)
        and canTarget(src,core:GetRole(target))
end

local function roster(src)
    -- Role management returns only editable accounts. Build the online list independently.
    local permissions = core:GetPermissions(src)
    local result = permissions.ManageRoles and core:GetRoleRoster(src) or {}
    local editable = {}
    for _,entry in pairs(result.players or {}) do editable[tonumber(entry.id)] = entry end

    result.players = {}
    for _,id in ipairs(GetPlayers()) do
        local target = tonumber(id)
        local account = core:GetAccountId(target)
        local ready = account ~= nil and core:GetCharacter(target) ~= nil
        local self = target == src
        local player = {id=target,name=GetPlayerName(target) or id,account=account,self=self,joining=not ready}
        if ready then
            local role = core:GetRole(target)
            local entry = editable[target]
            if entry and entry.account == account then
                player.editable,player.overrides = true,entry.overrides
            end
            if permissions.ManageRoles then player.role = role end
            if canTarget(src,role) then
                player.canManageInventory=permissions.ManageInventory
                player.canAct=permissions.WarnPlayer or permissions.KickPlayer or permissions.KillPlayer
                    or permissions.HealPlayer or permissions.SpectatePlayer
                player.canBan=permissions.BanPlayer and role~='owner'
                player.canFreeze = permissions.FreezePlayer
                player.canTeleport = permissions.TeleportPlayer
                player.frozen = frozen[target] ~= nil
            end
        end
        result.players[#result.players+1] = player
    end
    table.sort(result.players,function(a,b) return a.id < b.id end)
    return result
end

local function teleportPlayer(src,d)
    if not core:HasPermission(src,'TeleportPlayer') then return 'DENIED' end
    local target = d.id
    if type(target) ~= 'number' or not core:GetCharacter(target)
        or not d.account or core:GetAccountId(target) ~= d.account or not canTarget(src,core:GetRole(target))
        or (d.mode ~= 'go' and d.mode ~= 'bring') then return 'STALE' end
    if GetPlayerRoutingBucket(src) ~= GetPlayerRoutingBucket(target) then return 'PLAYER_INSTANCE' end

    local mover,anchor = src,target
    if d.mode == 'bring' then mover,anchor = target,src end
    if frozen[mover] then return 'PLAYER_FROZEN' end
    local ped,other = GetPlayerPed(mover),GetPlayerPed(anchor)
    if ped == 0 or other == 0 then return 'STALE' end
    local vehicle = GetVehiclePedIsIn(ped,false)
    if vehicle ~= 0 and (GetPedInVehicleSeat(vehicle,-1) ~= ped or hasOtherPlayers(mover,vehicle)) then
        return 'PLAYER_VEHICLE'
    end

    -- Use the server's current position and leave room beside the destination.
    local pos = GetEntityCoords(other)
    local yaw = math.rad(GetEntityHeading(other))
    local gap = vehicle ~= 0 and 5.0 or (GetVehiclePedIsIn(other,false) ~= 0 and 3.0 or 1.5)
    local point = {mode='coords',x=pos.x+math.cos(yaw)*gap,y=pos.y+math.sin(yaw)*gap,z=pos.z+0.25}
    print(('EWE account %d requested %s for account %d'):format(core:GetAccountId(src),d.mode,d.account))
    if mover == src then return 'teleport',point end
    TriggerClientEvent('ewe:admin:reply',mover,'teleport',point)
    return 'bringSent'
end

local function setFrozen(target,actor)
    frozen[target] = actor
    flying[target] = nil
    core:FreezePlayer(target,actor ~= nil,actor==target)
end

-- Release temporary actions if the staff member leaves or loses access.
CreateThread(function()
    while true do
        Wait(1000)
        for target,actor in pairs(frozen) do
            if not canFreeze(actor,target) or not core:GetCharacter(actor) then setFrozen(target,nil) end
        end
        for src in pairs(flying) do
            if not core:HasPermission(src,'NoClip') or not core:GetCharacter(src) then
                flying[src] = nil
                TriggerClientEvent('ewe:admin:flight',src,false)
            end
        end
    end
end)

local function handle(src,action,d,limit)
    if frozen[src] and not (frozen[src]==src and action=='freeze' and d.id==src and d.enabled==false) then
        return 'FROZEN'
    end
    local kind,data=AdminActions.handle(src,action,d)
    if kind then return kind,data end
    if action == 'open' then
        local p=core:GetPermissions(src)
        local registry=core:GetPermissionRegistry()
        local allowed=p.ManageRoles
        for key in pairs(registry) do if p[key] then allowed=true break end end
        if not allowed then return 'DENIED' end
        return 'open',{permissions=p,registry=registry,role=core:GetRole(src),title=core:GetRoleTitle(src),
            types=core:GetWeatherTypes(),god=core:IsGodmode(src),
            durations=Config.BanDurations,maxMinutes=Config.MaxBanMinutes,canList=AdminActions.canList(p)}
    elseif action=='players' and AdminActions.canList(core:GetPermissions(src)) then
        return 'players',roster(src)
    elseif action == 'teleportPlayer' then
        return teleportPlayer(src,d)
    elseif action == 'freeze' and core:HasPermission(src,'FreezePlayer') then
        if type(d.id) ~= 'number' or not canFreeze(src,d.id) or core:GetAccountId(d.id) ~= d.account
            or type(d.enabled) ~= 'boolean' then return 'STALE' end
        if d.enabled ~= (frozen[d.id] ~= nil) then
            setFrozen(d.id,d.enabled and src or nil)
        end
        print(('EWE account %d set freeze on account %d to %s'):format(core:GetAccountId(src),d.account,d.enabled))
        return 'players',roster(src)
    elseif action == 'noclip' and core:HasPermission(src,'NoClip') then
        flying[src] = d.enabled == true or nil
        return 'noclip',{enabled=flying[src] == true}
    elseif action == 'deleteVehicle' then
        return deleteVehicle(src,d)
    elseif action == 'repair' and core:HasPermission(src,'RepairVehicle') then
        local ped = GetPlayerPed(src)
        local vehicle = GetVehiclePedIsIn(ped,false)
        if vehicle == 0 or GetPedInVehicleSeat(vehicle,-1) ~= ped then return 'NEED_DRIVER' end
        return 'repair',{net=NetworkGetNetworkIdFromEntity(vehicle)}
    elseif action == 'save' and core:HasPermission(src,'ManageRoles') then
        if not core:SetAccountRole(src,d.id,d.account,d.role,d.overrides) then return 'SAVE_FAILED' end
        return 'saved',roster(src)
    elseif action == 'vehicle' then
        return spawn(src,d,limit)
    elseif action == 'teleport' and core:HasPermission(src,'Teleport') then
        if d.mode == 'coords' then
            for _,key in ipairs({'x','y','z'}) do
                if type(d[key]) ~= 'number' or not (math.abs(d[key]) <= 10000) then return 'INVALID_COORDS' end
            end
            if d.z < -200 or d.z > 2000 then return 'INVALID_COORDS' end
            return 'teleport',{mode=d.mode,x=d.x,y=d.y,z=d.z}
        elseif d.mode == 'waypoint' or d.mode == 'return' then
            return 'teleport',{mode=d.mode}
        end
        return 'INVALID_COORDS'
    end
    return 'DENIED'
end

function AdminActions.request(src,action,d)
    if type(d) ~= 'table' or type(action) ~= 'string' then return end
    local limit = limits[src] or {}
    limits[src] = limit
    local now = GetGameTimer()
    if limit.busy then return end
    if not limit.reset or now >= limit.reset then
        limit.reset,limit.count = now+1000,0
    end
    limit.count = limit.count+1
    if limit.count > 10 then return end
    if not core:GetCharacter(src) then return end
    limit.busy = true
    local actor=core:GetAccountId(src)
    -- The menu closes on freeze. Reopening it releases only a self-imposed freeze.
    if action=='open' and frozen[src]==src then
        action,d='freeze',{id=src,account=actor,enabled=false}
    end
    local ok,kind,data = pcall(handle,src,action,d,limit)
    limit.busy = false
    if ok and kind and kind:match('^[a-z]') and action~='open' and action~='players'
        and action~='warnings' and action~='bans' and action~='mods' then
        local details={}
        for _,key in ipairs({'model','net','plate','role','enabled','mode','minutes','banId','hour','minute','second','day','month','year','weather','seconds','reason','message','level','icon','key','value'}) do
            local v=d[key]
            if type(v)=='number' or type(v)=='boolean' or (type(v)=='string' and #v<=255) then details[key]=v end
        end
        local targeted={save=true,freeze=true,teleportPlayer=true,heal=true,kill=true,kick=true,ban=true,warn=true,spectate=true}
        core:LogAdminAction(actor,action,targeted[action] and d.account or nil,details)
    end
    if limits[src] ~= limit then return end
    if not ok then
        print(('EWE admin request failed: %s'):format(kind))
        kind,data = 'FAILED',nil
    elseif (action == 'teleport' and kind == 'teleport') or kind == 'vehicle' then
        print(('EWE account %d requested %s %s'):format(core:GetAccountId(src),kind,kind == 'vehicle' and d.model or d.mode))
    end
    TriggerClientEvent('ewe:admin:reply',src,kind,data)
end

RegisterNetEvent('ewe:admin:request',function(action,d)
    AdminActions.request(source,action,d)
end)

-- Only replace the server-recorded vehicle after the new one has streamed in.
RegisterNetEvent('ewe:admin:vehicleReady',function(net)
    local src = source
    local limit = limits[src]
    local pending = limit and limit.replacement
    if not pending or pending.net ~= net then return end
    limit.replacement = nil
    local previous,vehicle = pending.previous,pending.vehicle
    if not DoesEntityExist(previous) then return end
    local ped = GetPlayerPed(src)
    local current = pending.enter and vehicle or previous
    -- The client acknowledgement can arrive before OneSync updates the driver seat.
    if pending.enter then
        local deadline = math.min(pending.expires,GetGameTimer()+1200)
        while DoesEntityExist(vehicle) and GetGameTimer() < deadline do
            if GetVehiclePedIsIn(ped,false) == vehicle and GetPedInVehicleSeat(vehicle,-1) == ped then break end
            Wait(50)
            if limits[src] ~= limit or GetPlayerPed(src) ~= ped then return end
        end
    end
    if not DoesEntityExist(previous) then return end
    if GetGameTimer() > pending.expires or frozen[src] or not core:GetCharacter(src)
        or not core:HasPermission(src,'DeleteVehicle')
        or not core:HasPermission(src,'SpawnVehicle') or ped == 0 or not DoesEntityExist(vehicle)
        or NetworkGetNetworkIdFromEntity(previous) ~= pending.originalNet
        or NetworkGetNetworkIdFromEntity(vehicle) ~= net or previous == vehicle
        or GetVehiclePedIsIn(ped,false) ~= current or GetPedInVehicleSeat(current,-1) ~= ped
        or hasOtherPlayers(src,previous) then
        return TriggerClientEvent('ewe:admin:reply',src,'REPLACE_SKIPPED')
    end
    if not core:DeleteVehicle(previous,ped) then TriggerClientEvent('ewe:admin:reply',src,'REPLACE_SKIPPED') end
end)

RegisterNetEvent('ewe:admin:landed',function() flying[source] = nil end)

AddEventHandler('playerDropped',function()
    local src = source
    limits[src],frozen[src],flying[src] = nil,nil,nil
    for target,actor in pairs(frozen) do
        if actor == src then setFrozen(target,nil) end
    end
end)

AddEventHandler('onResourceStop',function(name)
    if name==GetCurrentResourceName() and GetResourceState('ewe-core')=='started' then
        for target in pairs(frozen) do core:FreezePlayer(target,false) end
    end
end)
