-- DO NOT REMOVE
Config = Config or {}

-- Resource Settings
Config.Language = 'en-NZ'
Config.PrimaryColour = '#795cf5'

-- Admin Menu
Config.Command = 'adminmenu'
Config.Keybind = 'F10'

-- NoClip Settings
Config.NoClip = {
    Command = 'noclip',
    FirstPersonOnFoot = true,
    FirstPersonInVehicle = false,
    AllowPauseMenu = false,
    Speed = 1.0, -- Starting speed and middle mouse reset
    MaxSpeed = 16.0,
}

-- Vehicle Settings
Config.DeleteVehicleRange = 5.0 -- Metres, when on foot
Config.EnterVehicle = true
Config.SpawnCooldown = 3000 -- Milliseconds

-- Moderation settings (minutes, 0 for permanent)
Config.BanDurations = {60, 360, 720, 1440, 4320, 10080, 20160, 43200, 0}
Config.MaxBanMinutes = 5256000
Config.AnnouncementDuration = 10000 -- Default in milliseconds
Config.MaxAnnouncementDuration = 300000 -- Maximum in milliseconds

-- Lucide glyphs from ewe-ui
Config.AnnouncementIcons = {
    ['megaphone'] = 57909,
    ['info'] = 57593,
    ['circle-check'] = 57894,
    ['triangle-alert'] = 57747,
    ['circle-x'] = 57476,
    ['bell'] = 57433,
    ['radio'] = 57666,
    ['siren'] = 58095,
    ['clock'] = 57479,
    ['timer'] = 57824,
    ['calendar'] = 57443,
    ['server'] = 57683,
    ['wrench'] = 57777,
    ['shield-alert'] = 57854,
    ['cloud-rain'] = 57486,
    ['sun'] = 57720,
    ['car'] = 57813,
    ['map-pin'] = 57617,
    ['users'] = 57764,
    ['heart'] = 57586,
    ['trophy'] = 58227,
    ['gift'] = 57569,
    ['party-popper'] = 58179,
    ['star'] = 57718,
}
