local catalog = {
    { title = "我家里有蜘蛛",       color = { 162, 67, 75 },  tint = { 244, 220, 216 }, caption = "一根细丝，一次小小的相遇。" },
    { title = "I really like you", color = { 31, 111, 130 }, tint = { 217, 240, 244 }, caption = "把喜欢说给你听。" },
    { title = "行星环",             color = { 181, 64, 67 },  tint = { 252, 219, 218 }, caption = "绕着一颗小小的行星。" },
    { title = "焦糖星",             color = { 139, 89, 61 },  tint = { 246, 230, 210 }, caption = "一颗焦糖味的星星。" },
    { title = "甜蜜魔法",           color = { 151, 63, 82 },  tint = { 246, 223, 225 }, caption = "今天的魔法带着一点甜。" },
    { title = "温软宇宙",           color = { 104, 87, 157 }, tint = { 233, 228, 248 }, caption = "在温柔的宇宙漂一会儿。" },
    { title = "她追逐着月光的尽头", color = { 81, 95, 147 },  tint = { 226, 231, 246 }, caption = "请把这一晚的月光留住。" },
    { title = "八珍玉食",           color = { 158, 67, 57 },  tint = { 248, 228, 217 }, caption = "人间烟火，恰好入歌。" },
    { title = "泛泛人类不会祈祷",   color = { 70, 103, 148 }, tint = { 222, 233, 247 }, caption = "听听海浪是怎么说的。" },
    { title = "玛德琳娜电塔",       color = { 94, 74, 159 },  tint = { 231, 225, 250 }, caption = "远处的光，悄悄亮了起来。" },
    { title = "心跳叮叮咚",         color = { 166, 57, 108 }, tint = { 250, 224, 237 }, caption = "听，心跳有自己的节拍。" },
    { title = "夏天幻游日记",       color = { 154, 76, 79 },  tint = { 249, 230, 216 }, caption = "把这一天写进夏天的日记。" },
}

---@class WarmaTrack
---@field title string
---@field color integer[]
---@field tint integer[]
---@field caption string
---@field path string
---@field number string

---@type WarmaTrack[]
local tracks = {}
for index, row in ipairs(catalog) do
    local number = string.format("%02d", index)
    tracks[index] = {
        title = row.title, color = row.color, tint = row.tint, caption = row.caption,
        number = number, path = "Warma/Music/" .. number .. ".ogg",
    }
end
return tracks
