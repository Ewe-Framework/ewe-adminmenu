local config = Config.NoClip
local flight, landing
local speed = config.Speed

RegisterCommand(config.Command,function()
    if Admin.busy or Admin.frozen or IsNuiFocused() or not exports['ewe-core']:IsReady() then return end
    TriggerServerEvent('ewe:admin:request','noclip',{enabled=not Admin.flying})
end,false)

local function capture(entity)
    return {
        id=entity, visible=IsEntityVisible(entity), alpha=GetEntityAlpha(entity),
        damage=GetEntityCanBeDamaged(entity)
    }
end

local function restoreDamage(s)
    for _,part in ipairs(s.parts) do
        if DoesEntityExist(part.id) then
            local immune=not part.damage
            if part.id==PlayerPedId() then immune=exports['ewe-core']:IsGodmode() end
            SetEntityInvincible(part.id,immune)
        end
    end
end

local function endLanding()
    if not landing then return end
    restoreDamage(landing)
    landing = nil
end

-- Protect the last short drop while physics resumes, with a limit for water or overturned vehicles.
local function settle(s)
    landing = s
    local timeout = GetGameTimer()+4000
    CreateThread(function()
        Wait(100)
        while landing == s and DoesEntityExist(s.entity) and GetGameTimer() < timeout do
            if s.vehicle then
                if IsVehicleOnAllWheels(s.entity) then break end
            elseif not IsEntityInAir(s.ped) and not IsPedFalling(s.ped) and not IsPedRagdoll(s.ped) then
                break
            end
            Wait(50)
        end
        if landing == s then endLanding() end
    end)
end

function Admin.StopFlight(normalExit)
    endLanding()
    local s = flight
    if not s then return end
    flight,Admin.flying = nil,false
    if s.camera and DoesCamExist(s.camera) then
        SetGameplayCamRelativeHeading(0.0)
        RenderScriptCams(false,normalExit == true,normalExit and 1000 or 0,true,true)
        DestroyCam(s.camera,false)
    end
    SetUserRadioControlEnabled(true)
    SetEveryoneIgnorePlayer(PlayerId(),false)
    SetPoliceIgnorePlayer(PlayerId(),false)
    for _,part in ipairs(s.parts) do
        if DoesEntityExist(part.id) then
            SetEntityVisible(part.id,part.visible,false)
            if part.alpha == 255 then ResetEntityAlpha(part.id)
            else SetEntityAlpha(part.id,part.alpha,false) end
        end
    end
    local entity = s.entity
    if DoesEntityExist(entity) then
        SetEntityVelocity(entity,0.0,0.0,0.0)
        SetEntityCollision(entity,s.collision,true)
        FreezeEntityPosition(entity,s.frozen)
        if s.vehicle then
            SetVehicleEngineOn(entity,s.engine,true,false)
            if s.grounded then SetVehicleOnGroundProperly(entity) end
        end
    end
    if normalExit then settle(s) else restoreDamage(s) end
    TriggerServerEvent('ewe:admin:landed')
end

RegisterNetEvent('ewe:admin:flight',function(enabled)
    if source == 65535 and not enabled then Admin.StopFlight() end
end)

local function setup(s)
    local entity = s.entity
    local first = config.FirstPersonOnFoot
    local behind,height = -2.0,0.5
    if s.vehicle then
        first = config.FirstPersonInVehicle
        behind,height = -4.5,2.0
        SetVehicleEngineOn(entity,false,true,true)
    else
        ClearPedTasksImmediately(s.ped)
    end
    if first then behind,height = s.vehicle and 0.5 or 0.0,1.0 end
    s.first = first
    FreezeEntityPosition(entity,true)
    SetEntityCollision(entity,false,false)
    SetEntityVelocity(entity,0.0,0.0,0.0)
    for _,part in ipairs(s.parts) do
        SetEntityInvincible(part.id,true)
        SetEntityVisible(part.id,false,false)
        SetEntityAlpha(part.id,first and 0 or 51,false)
    end
    SetEveryoneIgnorePlayer(PlayerId(),true)
    SetPoliceIgnorePlayer(PlayerId(),true)
    SetUserRadioControlEnabled(false)
    s.camera = CreateCam('DEFAULT_SCRIPTED_CAMERA',false)
    SetCamFov(s.camera,75.0)
    SetCamRot(s.camera,0.0,0.0,s.yaw,2)
    AttachCamToEntity(s.camera,entity,0.0,behind,height,true)
    SetCamActive(s.camera,true)
    RenderScriptCams(true,true,1000,false,false)
    s.ready = GetGameTimer() + (first and 1000 or 0)
    PlaySoundFrontend(-1,'SELECT','HUD_FRONTEND_DEFAULT_SOUNDSET',false)
    Admin.Notify('FLY','info')
end

local function axis(positive,negative)
    if IsDisabledControlPressed(0,positive) then return 1 end
    if IsDisabledControlPressed(0,negative) then return -1 end
    return 0
end

function Admin.RotateFlight(yaw,pitch)
    local s=flight
    if not s or s.exiting or not s.camera then return end
    s.yaw=(s.yaw-yaw)%360
    s.pitch=math.max(-89.0,math.min(89.0,s.pitch-pitch))
    SetCamRot(s.camera,s.pitch,0.0,s.yaw,2)
    SetEntityHeading(s.entity,s.yaw)
end

local function move(s)
    if not Admin.browsing then
        if IsDisabledControlJustReleased(0,348) then
            speed = config.Speed
        else
            local scroll = axis(15,14)
            speed = math.min(config.MaxSpeed,math.max(0.5,speed+scroll*0.5))
        end
        Admin.RotateFlight(GetDisabledControlNormal(0,220)*10.0,GetDisabledControlNormal(0,221)*5.0)
    end
    local scale = 1.0
    if IsDisabledControlPressed(0,21) then scale = 2.0
    elseif IsDisabledControlPressed(0,19) then scale = 4.0
    elseif IsDisabledControlPressed(0,36) then scale = 0.25 end

    local forward,strafe,rise = axis(32,33),axis(35,34),axis(44,46)
    -- Match the reference's half-metre step at 60 Hz, including its linear pitch response.
    local step = 30.0 * math.min(GetFrameTime(),0.05) * speed * scale
    local dest = GetOffsetFromEntityInWorldCoords(s.entity,strafe*step,forward*step,
        (rise+forward*s.pitch/89.0)*step)
    SetEntityCoordsNoOffset(s.entity,dest.x,dest.y,dest.z,true,true,true)
    RequestCollisionAtCoord(dest.x,dest.y,dest.z)
end

local function descend(s)
    if not s.probe then
        local pos = GetEntityCoords(s.entity)
        RequestCollisionAtCoord(pos.x,pos.y,pos.z)
        s.probe = StartShapeTestLosProbe(pos.x,pos.y,pos.z,pos.x,pos.y,-10000.0,1,s.entity,7)
        s.deadline = GetGameTimer()+750
    end
    local status,hit,point = GetShapeTestResult(s.probe)
    if status == 1 and GetGameTimer() < s.deadline then return end
    if status == 2 and (hit == true or hit == 1) then
        SetEntityCoords(s.entity,point.x,point.y,point.z,false,false,false,false)
        s.grounded = true
    end
    Admin.StopFlight(true)
    PlaySoundFrontend(-1,'CANCEL','HUD_FRONTEND_DEFAULT_SOUNDSET',false)
    Admin.Notify('LANDED','info')
end

local function run(s)
    setup(s)
    while flight == s do
        if PlayerPedId() ~= s.ped or Admin.ControlledEntity() ~= s.entity or IsEntityDead(s.ped)
            or not exports['ewe-core']:IsReady() then
            return Admin.StopFlight()
        end
        HudWeaponWheelIgnoreSelection()
        for group=0,2 do DisableAllControlActions(group) end
        EnableControlAction(0,245,true)
        if config.AllowPauseMenu and not Admin.browsing and not Admin.closing then EnableControlAction(0,200,true) end
        if not s.first then
            SetLocalPlayerVisibleLocally(true)
            if s.vehicle then SetEntityLocallyVisible(s.entity) end
        end
        if s.exiting then
            descend(s)
        elseif GetGameTimer() >= s.ready and (Admin.browsing or not IsNuiFocused()) and not IsPauseMenuActive() then
            move(s)
        end
        Wait(0)
    end
end

function Admin.Flight(enabled)
    if not enabled then
        if flight then flight.exiting = true end
        return
    end
    if flight or Admin.busy or Admin.frozen then return end
    local entity = Admin.ControlledEntity()
    if not entity then
        TriggerServerEvent('ewe:admin:landed')
        return Admin.Notify('DRIVER')
    end
    endLanding()
    local ped = PlayerPedId()
    local s = {
        entity=entity, ped=ped, vehicle=ped ~= entity, parts={capture(entity)},
        yaw=GetEntityHeading(entity), pitch=0.0, frozen=IsEntityPositionFrozen(entity),
        collision=not GetEntityCollisionDisabled(entity)
    }
    if s.vehicle then
        s.engine = GetIsVehicleEngineRunning(entity)
        table.insert(s.parts,capture(ped))
    end
    flight,Admin.flying = s,true
    CreateThread(function()
        local ok,err = pcall(run,s)
        if not ok then
            if flight == s then Admin.StopFlight() end
            print(('EWE NoClip failed: %s'):format(err))
            Admin.Notify('FAILED')
        end
    end)
end

