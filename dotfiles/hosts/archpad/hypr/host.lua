-- Monitors for archpad (ThinkPad T480)

-- Right external Dell (leftmost)
hl.monitor({
    output   = "DP-7",
    mode     = "1920x1080@60.00Hz",
    position = "0x0",
    scale    = 1.00,
})

-- Left external Dell (middle)
hl.monitor({
    output   = "DP-5",
    mode     = "1920x1080@60.00Hz",
    position = "1920x0",
    scale    = 1.00,
})

-- Laptop screen (rightmost)
hl.monitor({
    output   = "eDP-1",
    mode     = "2560x1440@60.00Hz",
    position = "3840x0",
    scale    = 1.60,
})
