local core=exports['ewe-core']
local overrides={}
local revision=0
local toggles={freezeTime='time',freezeDate='date',freezeWeather='weather'}

local function publish(field,value,action)
    -- Replace the entire state bag value. Unchanged fields retain their revisions.
    revision=math.max(revision+1,GetGameTimer())
    local entry={}
    for k,v in pairs(value) do entry[k]=v end
    entry.revision=revision
    entry.action=action
    entry.frozen=action=='freeze'
    overrides[field]=entry
    GlobalState.EweWorldOverrides=overrides
    return true
end

local function change(field,d,frozen)
    if field=='time' then
        local second=d.second or 0
        if not core:IsValidTime(d.hour,d.minute,second) then return end
        if not frozen and not core:SetTime(d.hour,d.minute) then return end
        return {hour=d.hour,minute=d.minute,second=second}
    elseif field=='date' then
        if not core:IsValidDate(d.day,d.month,d.year) then return end
        if not frozen and not core:SetDate(d.day,d.month,d.year) then return end
        return {day=d.day,month=d.month,year=d.year}
    elseif field=='weather' then
        if not core:IsValidWeather(d.weather) then return end
        if not frozen and not core:SetWeather(d.weather,d.seconds) then return end
        return {type=d.weather,transition=frozen and 0 or d.seconds}
    end
end

function AdminActions.world(key,d)
    local field=toggles[key] or key
    local sync=GlobalState.EweWorldState
    if sync and sync[field] and GetResourceState('ewe-weathersync')=='started' then
        local action='set'
        if toggles[key] then
            if type(d.enabled)~='boolean' then return false end
            action=d.enabled and 'freeze' or 'release'
        elseif field=='time' then d.second=0 end
        return exports['ewe-weathersync']:Control(field,action,d)
    end
    local previous=overrides[field]
    local frozen=previous and previous.frozen or false
    if toggles[key] then
        if type(d.enabled)~='boolean' then return false end
        if d.enabled==frozen then return true end
        if not d.enabled then
            return publish(field,previous,'release')
        end
        frozen=true
    elseif field=='time' then
        d.second=0
    end

    local value=change(field,d,frozen)
    if not value then return false end
    return publish(field,value,frozen and 'freeze' or 'set')
end

-- Mirror managed overrides for consumers without running two sets of locks.
local function mirror(world)
    local changed=false
    for _,field in ipairs({'time','date','weather'}) do
        local item=world and world[field]
        local old=overrides[field]
        if item and item.override then
            if not old or old.revision~=item.revision or not old.managed then
                local entry={managed=true,revision=item.revision,frozen=item.frozen,
                    action=item.frozen and 'freeze' or 'set'}
                if field=='time' then entry.hour,entry.minute,entry.second=item.hour,item.minute,item.second
                elseif field=='date' then entry.day,entry.month,entry.year=item.day,item.month,item.year
                else entry.type=item.current end
                overrides[field]=entry
                changed=true
            end
        elseif old and (item or old.managed) then
            overrides[field]=nil
            changed=true
        end
    end
    if changed then GlobalState.EweWorldOverrides=overrides end
end
AddEventHandler('ewe:weathersync:updated',mirror)
mirror(GlobalState.EweWorldState)

AddEventHandler('onResourceStop',function(name)
    if name=='ewe-weathersync' then mirror(nil) end
    if name==GetCurrentResourceName() then GlobalState.EweWorldOverrides=nil end
end)
