local core=exports['ewe-core']
local locale=Admin.Locale
local watching

RegisterNetEvent('ewe:notice',function(kind,message,duration)
    if source~=65535 then return end
    if kind=='warning' then
        exports['ewe-ui']:Notify({type='warning',title=locale.WARNING,message=message,duration=duration or 10000})
    end
end)

RegisterNetEvent('ewe:announcement',function(message,duration,level,icon,title,styles)
    if source~=65535 then return end
    exports['ewe-ui']:Announcement({message=message,duration=duration or Config.AnnouncementDuration,
        level=level,icon=Config.AnnouncementIcons[icon] or Config.AnnouncementIcons.megaphone,
        title=title or locale.ANNOUNCEMENTS,styles=styles})
end)

function Admin.StopSpectate()
    if watching then core:StopSpectating() end
end

AddEventHandler('ewe:spectate:started',function(owner)
    if owner==GetCurrentResourceName() then Admin.Notify('STOP_WATCHING','info') end
end)
AddEventHandler('ewe:spectate:lost',function(owner)
    if owner==GetCurrentResourceName() then Admin.Notify('STALE') end
end)
AddEventHandler('ewe:spectate:ended',function(owner)
    if owner~=GetCurrentResourceName() then return end
    watching,Admin.busy=false,false
    TriggerServerEvent('ewe:admin:stopWatching')
end)
RegisterNetEvent('ewe:admin:stopWatching',function()
    if source==65535 then Admin.StopSpectate() end
end)

local function spectate(d)
    Admin.Close()
    Admin.StopFlight()
    if Admin.busy or not core:SpectatePlayer(d) then
        TriggerServerEvent('ewe:admin:stopWatching')
        return Admin.Notify('ON_FOOT')
    end
    watching,Admin.busy=true,true
end

local function position()
    local ped=PlayerPedId()
    local p=GetEntityCoords(ped)
    return ('%.2f, %.2f, %.2f, %.2f'):format(p.x,p.y,p.z,GetEntityHeading(ped))
end
local function display(enabled)
    if Admin.coords==enabled then return end
    Admin.coords=enabled
    if not enabled then
        if GetResourceState('ewe-ui')=='started' then exports['ewe-ui']:PositionPanel(false) end
        return
    end
    CreateThread(function()
        local previous
        while Admin.coords do
            local value=position()
            if previous~=value then
                exports['ewe-ui']:PositionPanel({value=value,heading=locale.HEADING,colour=Config.PrimaryColour})
                previous=value
            end
            Wait(100)
        end
    end)
end

function Admin.Reset()
    Admin.StopSpectate()
    display(false)
end
AddEventHandler('ewe:player:killing',function()
    Admin.Close()
    Admin.StopSpectate()
    Admin.StopFlight()
end)

function Admin.Handle(kind,data,open)
    if kind=='spectate' then
        if open then spectate(data) else TriggerServerEvent('ewe:admin:stopWatching') end
    elseif kind=='coords' then
        if open or not data.enabled then display(data.enabled) end
        if open then Admin.Update(kind,data) end
    elseif kind=='copy' then exports['ewe-ui']:CopyText(position(),locale.COPIED)
    elseif kind=='mods' or kind=='modify' then
        if open or kind=='modify' then Admin.Modify(kind,data) end
    elseif kind=='done' or kind=='warnings' or kind=='bans' then
        if kind=='done' then data.world=Admin.World() end
        if kind=='done' and data.action~='announce' then Admin.Notify('DONE','success') end
        if open then Admin.Update(kind,data) end
    else return false end
    return true
end
