local core=exports['ewe-core']
local locks={}

function Admin.World()
    local world=core:GetWorld()
    world.timeFrozen=not not locks.time
    world.dateFrozen=not not locks.date
    world.weatherFrozen=not not locks.weather
    if locks.time then
        world.hour,world.minute,world.second=locks.time.hour,locks.time.minute,locks.time.second
    end
    if locks.date then
        world.day,world.month,world.year=locks.date.day,locks.date.month,locks.date.year
    end
    if locks.weather then world.weather=locks.weather.type end
    if GetResourceState('ewe-weathersync')=='started' then
        local sync=exports['ewe-weathersync']:GetGlobalWorld()
        for _,field in ipairs({'time','date','weather'}) do
            local item=sync[field]
            if item then
                world[field..'Frozen']=item.frozen
                if field=='time' then world.hour,world.minute,world.second=item.hour,item.minute,item.second
                elseif field=='date' then world.day,world.month,world.year=item.day,item.month,item.year
                else world.weather=item.current end
            end
        end
    end
    return world
end

-- Keep the time shown in an open menu current between server snapshots.
CreateThread(function()
    local hour,minute
    while true do
        Wait(500)
        if Admin.browsing then
            local world=Admin.World()
            if hour~=world.hour or minute~=world.minute then
                hour,minute=world.hour,world.minute
                Admin.Update('clock',world)
            end
        else hour,minute=nil,nil end
    end
end)

-- Midnight advances the game date even when only the calendar should be held.
local function holdDate(date)
    core:SetDate(date.day,date.month,date.year)
    CreateThread(function()
        while locks.date==date do
            Wait(250)
            if locks.date~=date then return end
            local day,month,year=core:GetDate()
            if day~=date.day or month~=date.month or year~=date.year then
                core:SetDate(date.day,date.month,date.year)
            end
        end
    end)
end

local function update(field,entry,refresh)
    local previous=locks[field]
    if entry and entry.managed then
        locks[field]=nil
        return
    end
    if entry and entry.frozen then
        if previous and previous.revision==entry.revision and not refresh then return end
        locks[field]=entry
        if field=='time' then core:FreezeTime(entry.hour,entry.minute,entry.second)
        elseif field=='date' then holdDate(entry)
        else core:FreezeWeather(entry.type) end
    elseif previous then
        locks[field]=nil
        if field=='time' then core:UnfreezeTime()
        elseif field=='weather' then core:UnfreezeWeather()
        else core:SetDate(previous.day,previous.month,previous.year) end
    end
end

local function apply(state,refresh)
    -- Core delivers one-time changes to connected clients. Never replay them on join.
    state=state or {}
    local world=GetResourceState('ewe-weathersync')=='started' and exports['ewe-weathersync']:GetWorld() or {}
    for _,field in ipairs({'time','date','weather'}) do
        if not world[field] then update(field,state[field],refresh) end
    end
    Admin.Update('world',Admin.World())
end

AddEventHandler('ewe:weathersync:updated',function(world)
    local overrides=GlobalState.EweWorldOverrides or {}
    for _,field in ipairs({'time','date','weather'}) do
        if world[field] then
            -- A private preset temporarily takes priority over standalone locks too.
            locks[field]=nil
        else
            update(field,overrides[field])
        end
    end
    Admin.Update('world',Admin.World())
end)

AddEventHandler('ewe:world:applied',function()
    Admin.Update('world',Admin.World())
end)

AddStateBagChangeHandler('EweWorldOverrides','global',function(_,_,value)
    apply(value)
end)
local function restore()
    local value=GlobalState.EweWorldOverrides
    if value or next(locks) then apply(value,true) end
end
AddEventHandler('ewe:player:ready',restore)
AddEventHandler('onClientResourceStart',function(name)
    if name==GetCurrentResourceName() then restore() end
end)
AddEventHandler('onClientResourceStop',function(name)
    if name~=GetCurrentResourceName() or GetResourceState('ewe-core')~='started' then return end
    if locks.time then core:UnfreezeTime() end
    if locks.weather then core:UnfreezeWeather() end
end)
