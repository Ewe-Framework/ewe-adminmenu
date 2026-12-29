local core=exports['ewe-core']
function Admin.VehicleType(model) return core:ResolveVehicleType(model) end
function Admin.VehicleOptions() return core:GetVehicleModels() end

local function vehicleLabel(key)
    if not key or key == '' or key == 'NULL' or key == 'CARNOTFOUND' then return end
    local label = GetLabelText(key)
    if label and label ~= '' and label ~= 'NULL' then return label end
end

function Admin.DeleteTarget()
    local ped = PlayerPedId()
    local vehicle = GetVehiclePedIsIn(ped,false)
    if vehicle == 0 then
        vehicle=core:GetClosestVehicle(Config.DeleteVehicleRange,true)
    elseif GetPedInVehicleSeat(vehicle,-1) ~= ped or GetVehicleNumberOfPassengers(vehicle) > 0 then
        return nil,'DELETE_OCCUPIED'
    end
    if vehicle == 0 or not NetworkGetEntityIsNetworked(vehicle) then return nil,'DELETE_MISSING' end
    local model = GetEntityModel(vehicle)
    local label = vehicleLabel(GetDisplayNameFromVehicleModel(model)) or GetDisplayNameFromVehicleModel(model)
    local plate = (GetVehicleNumberPlateText(vehicle) or ''):match('^%s*(.-)%s*$')
    return {entity=vehicle,net=VehToNet(vehicle),model=model,label=label,plate=plate}
end

function Admin.Vehicle(data)
    if not data.enter and not data.replace then return end
    local timeout = GetGameTimer()+5000
    repeat
        if NetworkDoesEntityExistWithNetworkId(data.net) then
            local vehicle = NetToVeh(data.net)
            if vehicle ~= 0 then
                local ped = PlayerPedId()
                if data.enter and IsVehicleSeatFree(vehicle,-1) then
                    SetPedIntoVehicle(ped,vehicle,-1)
                end
                if not data.enter or GetPedInVehicleSeat(vehicle,-1) == ped then
                    if data.replace then TriggerServerEvent('ewe:admin:vehicleReady',data.net) end
                    return
                end
            end
        end
        Wait(50)
    until GetGameTimer() > timeout
    Admin.Notify('SPAWN_FAILED')
end

function Admin.Repair(net)
    local ped = PlayerPedId()
    local vehicle = GetVehiclePedIsIn(ped,false)
    if vehicle == 0 or VehToNet(vehicle) ~= net or GetPedInVehicleSeat(vehicle,-1) ~= ped
        or not NetworkHasControlOfEntity(vehicle) then return Admin.Notify('NEED_DRIVER') end
    if not core:RepairVehicle(vehicle) then return Admin.Notify('FAILED') end
    Admin.Notify('REPAIRED','success')
end
