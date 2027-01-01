local core=exports['ewe-core']
local permissions={
    identifiers='ViewIdentifiers',kicks='KickPlayer',ban_history='BanPlayer',
    announce='Announcements',warn='WarnPlayer',warnings='WarnPlayer',kick='KickPlayer',
    ban='BanPlayer',bans='BanPlayer',unban='BanPlayer',heal='HealPlayer',healSelf='HealPlayer',
    kill='KillPlayer',spectate='SpectatePlayer',god='Godmode',coords='DisplayCoords',copy='DisplayCoords',
    time='ChangeTime',date='ChangeDate',weather='ChangeWeather',
    freezeTime='ChangeTime',freezeDate='ChangeDate',freezeWeather='ChangeWeather',
    mods='ModifyVehicle',modify='ModifyVehicle',changePlate='ModifyVehicle'
}
local targeted={warn=true,warnings=true,kick=true,kicks=true,ban=true,ban_history=true,identifiers=true,
    heal=true,kill=true,spectate=true}
local identifierTypes={license=true,license2=true,fivem=true,steam=true,discord=true,xbl=true,live=true}
local watching,gods,displays,editing={},{},{},{}
AdminActions={}

function AdminActions.canList(p)
    return p.ViewIdentifiers or p.ManageRoles or p.ManageInventory or p.FreezePlayer or p.TeleportPlayer or p.BanPlayer or p.WarnPlayer
        or p.HealPlayer or p.KillPlayer or p.KickPlayer or p.SpectatePlayer
end

local function stop(src)
    local target=watching[src]
    if not target then return end
    watching[src]=nil
    TriggerClientEvent('ewe:admin:stopWatching',src)
    if target.id~=src then core:TrackSpectator(src,false) end
end
RegisterNetEvent('ewe:admin:endModifications',function() editing[source]=nil end)
RegisterNetEvent('ewe:admin:stopWatching',function() stop(source) end)
AddEventHandler('playerDropped',function()
    local src=source
    gods[src],displays[src],watching[src],editing[src]=nil,nil,nil,nil
    for actor,t in pairs(watching) do if t.id==src then stop(actor) end end
end)
AddEventHandler('onResourceStop',function(name)
    if name~=GetCurrentResourceName() or GetResourceState('ewe-core')~='started' then return end
    for src in pairs(watching) do stop(src) end
    for src in pairs(gods) do core:SetGodmode(src,false) end
end)

local function eligible(src,id,account,key)
    return type(id)=='number' and account and core:GetAccountId(id)==account
        and core:GetCharacter(id) and core:CanManagePlayer(src,id,key)
end

CreateThread(function()
    while true do
        Wait(1000)
        for src,t in pairs(watching) do
            if not eligible(src,t.id,t.account,'SpectatePlayer')
                or GetPlayerRoutingBucket(src)~=GetPlayerRoutingBucket(t.id) then stop(src) end
        end
        for src in pairs(gods) do
            if not core:IsGodmode(src) then gods[src]=nil
            elseif not core:HasPermission(src,'Godmode') then core:SetGodmode(src,false) gods[src]=nil end
        end
        for src,vehicle in pairs(editing) do
            if not core:HasPermission(src,'ModifyVehicle') or not DoesEntityExist(vehicle)
                or GetPedInVehicleSeat(vehicle,-1)~=GetPlayerPed(src) then
                editing[src]=nil
                TriggerClientEvent('ewe:admin:reply',src,'DENIED')
            end
        end
        for src in pairs(displays) do
            if not core:HasPermission(src,'DisplayCoords') then
                displays[src]=nil
                TriggerClientEvent('ewe:admin:reply',src,'coords',{enabled=false})
            end
        end
    end
end)

local function changePlate(src,vehicle,d)
    if type(d.plate) ~= 'string' or #d.plate > 8 or not d.plate:match('^[A-Za-z0-9 ]+$')
        or not d.plate:find('[A-Za-z0-9]') then return 'PLATE_HINT' end
    local plate = d.plate:match('^ *(.-) *$'):upper()
    if core:GetVehiclePlate(vehicle) ~= d.previous
        or GetEntityRoutingBucket(vehicle) ~= GetPlayerRoutingBucket(src) then return 'PLATE_STALE' end
    if plate == d.previous then return 'plateChanged' end

    return core:SetVehiclePlate(vehicle,plate) and 'plateChanged' or 'PLATE_FAILED'
end

function AdminActions.handle(src,key,d)
    if watching[src] then
        if key ~= 'open' then return 'DENIED' end
        -- F10 is disabled while spectating locally. Clear a missed stop event
        -- before the normal menu permission check.
        stop(src)
    end
    local perm=permissions[key]
    if not perm then return end
    if not core:HasPermission(src,perm) then return 'DENIED' end
    local id=d.id
    if targeted[key] and not eligible(src,id,d.account,perm) then return 'STALE' end
    local ok
    if key=='spectate' then
        if GetPlayerRoutingBucket(src)~=GetPlayerRoutingBucket(id) then return 'PLAYER_INSTANCE' end
        if GetVehiclePedIsIn(GetPlayerPed(src),false)~=0 or core:IsPlayerDead(src) then return 'ON_FOOT' end
        local ped=GetPlayerPed(id)
        if ped==0 or watching[id] then return 'STALE' end
        local pos=GetEntityCoords(ped)
        watching[src]={id=id,account=d.account}
        if src~=id then core:TrackSpectator(src,true) end
        return 'spectate',{id=id,x=pos.x,y=pos.y,z=pos.z}
    elseif key=='identifiers' then
        local rows={}
        for _,value in ipairs(GetPlayerIdentifiers(id)) do
            local kind=value:match('^([^:]+):')
            if identifierTypes[kind] then rows[#rows+1]=value end
        end
        table.sort(rows)
        return 'records',{view=key,rows=rows,id=id,account=d.account}
    elseif key=='warnings' or key=='kicks' or key=='ban_history' or key=='bans' then
        local page=d.page or 0
        if type(page)~='number' or not math.tointeger(page) or page<0 or page>=1000000 then return 'FAILED' end
        local account=targeted[key] and d.account or nil
        local rows,more
        if key=='warnings' then rows,more=core:GetPlayerWarnings(account,page)
        elseif key=='kicks' then rows,more=core:GetPlayerKicks(account,page)
        else rows,more=core:GetPlayerBans(account,page) end
        if account and not eligible(src,id,account,perm) then return 'STALE' end
        return 'records',{view=key,rows=rows,more=more,page=page,id=id,account=account}
    elseif key=='heal' or key=='healSelf' then ok=core:HealPlayer(key=='heal' and id or src)
    elseif key=='kill' then ok=core:KillPlayer(id)
    elseif key=='warn' then ok=core:WarnPlayer(src,id,d.reason)
    elseif key=='kick' then ok=core:KickPlayer(src,id,d.reason)
    elseif key=='ban' then
        if core:GetRole(id)=='owner' or type(d.minutes)~='number' or d.minutes>Config.MaxBanMinutes then return 'DENIED' end
        ok=core:BanPlayer(src,id,d.reason,d.minutes)
    elseif key=='unban' then ok=core:UnbanPlayer(src,d.banId,d.reason)
    elseif key=='announce' then
        if not Config.AnnouncementIcons[d.icon] or type(d.level)~='string' then return 'FAILED' end
        if type(d.duration)~='number' or not math.tointeger(d.duration)
            or d.duration<1000 or d.duration>Config.MaxAnnouncementDuration then return 'FAILED' end
        ok=core:Announce(d.message,d.duration,d.level,d.icon,d.title,d.styles)
    elseif key=='god' then
        ok=core:SetGodmode(src,d.enabled)
        if ok then gods[src]=d.enabled or nil end
    elseif key=='coords' then
        if type(d.enabled)~='boolean' then return 'FAILED' end
        displays[src]=d.enabled or nil
        return 'coords',{enabled=d.enabled}
    elseif key=='copy' then return 'copy'
    elseif perm=='ChangeTime' or perm=='ChangeDate' or perm=='ChangeWeather' then ok=AdminActions.world(key,d)
    elseif perm=='ModifyVehicle' then
        local ped=GetPlayerPed(src)
        local vehicle=GetVehiclePedIsIn(ped,false)
        if vehicle==0 or GetPedInVehicleSeat(vehicle,-1)~=ped then
            return key=='changePlate' and 'PLATE_DRIVER' or 'MODIFY_DRIVER'
        end
        local net=NetworkGetNetworkIdFromEntity(vehicle)
        if key=='mods' then
            editing[src]=vehicle
        elseif net~=d.net or editing[src]~=vehicle then
            return 'DENIED'
        end
        if key=='changePlate' then return changePlate(src,vehicle,d) end
        if key=='modify' and (type(d.key)~='string' or #d.key>32 or
            (type(d.value)~='number' and type(d.value)~='string' and type(d.value)~='boolean')) then return 'FAILED' end
        return key,{net=net,key=d.key,value=d.value}
    end
    if ok then return 'done',{action=key,god=core:IsGodmode(src)} end
    return 'FAILED'
end
