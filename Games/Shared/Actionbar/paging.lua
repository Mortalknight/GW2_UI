---@class GW2
local GW = select(2, ...)

-- action page of the main bar per client, same order as blizzard: vehicle/override first, then shift paging, then forms
-- pages: 1-6 bar paging, 7-10 forms (bonusbar 1-4), 11 bonusbar 5, 12 vehicle/possess, 13 temp shapeshift, 14 override
local MAIN_BAR_PAGE_DRIVER = {
    Classic = "[bar:2]2;[bar:3]3;[bar:4]4;[bar:5]5;[bar:6]6;[bonusbar:1]7;[bonusbar:2]8;[bonusbar:3]9;[bonusbar:4]10;1",
    TBC = "[bar:2]2;[bar:3]3;[bar:4]4;[bar:5]5;[bar:6]6;[bonusbar:1]7;[bonusbar:2]8;[bonusbar:3]9;[bonusbar:4]10;1",
    Wrath = "[bonusbar:5]11;[bar:2]2;[bar:3]3;[bar:4]4;[bar:5]5;[bar:6]6;[bonusbar:1]7;[bonusbar:2]8;[bonusbar:3]9;[bonusbar:4]10;1",
    Mists = "[vehicleui][possessbar]12;[overridebar]14;[shapeshift]13;[bar:2]2;[bar:3]3;[bar:4]4;[bar:5]5;[bar:6]6;[bonusbar:1]7;[bonusbar:2]8;[bonusbar:3]9;[bonusbar:4]10;[bonusbar:5]11;1",
    Retail = "[vehicleui][possessbar]12;[overridebar]14;[shapeshift]13;[bar:2]2;[bar:3]3;[bar:4]4;[bar:5]5;[bar:6]6;[bonusbar:1]7;[bonusbar:2]8;[bonusbar:3]9;[bonusbar:4]10;[bonusbar:5]11;1",
    Forever = "[vehicleui][possessbar]12;[overridebar]14;[shapeshift]13;[bar:2]2;[bar:3]3;[bar:4]4;[bar:5]5;[bar:6]6;[bonusbar:1]7;[bonusbar:2]8;[bonusbar:3]9;[bonusbar:4]10;[bonusbar:5]11;1",
}

function GW.GetMainBarPageDriver()
    for client, driver in pairs(MAIN_BAR_PAGE_DRIVER) do
        if GW[client] then
            return driver
        end
    end
    return MAIN_BAR_PAGE_DRIVER.Retail
end
