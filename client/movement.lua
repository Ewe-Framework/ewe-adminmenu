function Admin.ControlledEntity()
    local ped = PlayerPedId()
    local vehicle = GetVehiclePedIsIn(ped,false)
    if vehicle == 0 then return ped end
    if GetPedInVehicleSeat(vehicle,-1) == ped and NetworkHasControlOfEntity(vehicle) then
        return vehicle
    end
end

AddEventHandler('ewe:player:frozen',function(enabled,selfFreeze)
    Admin.frozen=enabled
    if enabled then
        Admin.Close()
        Admin.StopFlight()
        Admin.StopSpectate()
    end
    Admin.Notify(enabled and (selfFreeze and 'SELF_FROZEN' or 'FROZEN') or 'RELEASED','info')
end)
