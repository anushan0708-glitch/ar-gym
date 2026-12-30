"""Tegner app-ikonet: en gul kettlebell på mørk bund med bogstaverne AR."""
from PIL import Image, ImageDraw, ImageFont
S = 1024
BG, Y = "#0F1211", "#FFD23F"
im = Image.new("RGB", (S, S), BG)
d = ImageDraw.Draw(im)
cx = S // 2
# Håndtaget: en tyk bue, der går ned i kuglen.
d.rounded_rectangle((cx - 200, 110, cx + 200, 520), 140, outline=Y, width=74)
# Kuglen, skåret flad i bunden som en rigtig kettlebell.
d.ellipse((cx - 300, 290, cx + 300, 890), fill=Y)
d.rectangle((0, 850, S, S), fill=BG)
font = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial Black.ttf", 270)
box = d.textbbox((0, 0), "AR", font=font)
d.text((cx - (box[2] - box[0]) / 2 - box[0], 585 - (box[3] - box[1]) / 2 - box[1]), "AR", font=font, fill=BG)
im.save("App/Assets.xcassets/AppIcon.appiconset/icon.png")
