import math
from PIL import Image, ImageDraw, ImageFilter

SIZE = 1024

def make_icon():
    img = Image.new("RGBA", (SIZE, SIZE), (11, 16, 32, 255))
    
    # Ambient radial glows (dark liquid glass palette)
    glows = [
        ((180, 140), 560, (43, 76, 140, 210)),
        ((860, 280), 520, (106, 58, 143, 185)),
        ((340, 820), 540, (15, 94, 107, 200)),
        ((760, 780), 420, (36, 118, 160, 140)),
    ]
    for (cx, cy), rad, col in glows:
        layer = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        d.ellipse([cx - rad, cy - rad, cx + rad, cy + rad], fill=col)
        layer = layer.filter(ImageFilter.GaussianBlur(radius=140))
        img = Image.alpha_composite(img, layer)

    # Translucent glass pill-case container (rounded rectangle)
    glass = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glass)
    pad = 136
    gd.rounded_rectangle([pad, pad + 36, SIZE - pad, SIZE - pad + 16], radius=140, fill=(255, 255, 255, 28), outline=(255, 255, 255, 92), width=8)
    # Inner 2x2 glass compartments
    inner_pad = 186
    gap = 28
    cw = (SIZE - inner_pad * 2 - gap) // 2
    ch = (SIZE - inner_pad * 2 - gap - 20) // 2
    comp_rects = [
        (inner_pad, inner_pad + 36, inner_pad + cw, inner_pad + 36 + ch),
        (inner_pad + cw + gap, inner_pad + 36, SIZE - inner_pad, inner_pad + 36 + ch),
        (inner_pad, inner_pad + 36 + ch + gap, inner_pad + cw, SIZE - inner_pad + 16),
        (inner_pad + cw + gap, inner_pad + 36 + ch + gap, SIZE - inner_pad, SIZE - inner_pad + 16),
    ]
    for r in comp_rects:
        gd.rounded_rectangle(r, radius=64, fill=(10, 18, 42, 125), outline=(255, 255, 255, 55), width=4)
    img = Image.alpha_composite(img, glass)

    # Draw glossy pills inside the 4 compartments
    pills = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    pd = ImageDraw.Draw(pills)

    # 1. Top-left: Gold softgel
    r0 = comp_rects[0]
    cx0, cy0 = (r0[0] + r0[2]) // 2, (r0[1] + r0[3]) // 2
    pd.ellipse([cx0 - 95, cy0 - 58, cx0 + 95, cy0 + 58], fill=(255, 210, 74, 235), outline=(255, 245, 200, 190), width=5)
    pd.ellipse([cx0 - 62, cy0 - 40, cx0 + 35, cy0 - 8], fill=(255, 255, 255, 165))

    # 2. Top-right: Rose & pearl two-tone capsule (tilted via helper layer)
    r1 = comp_rects[1]
    cx1, cy1 = (r1[0] + r1[2]) // 2, (r1[1] + r1[3]) // 2
    cap = Image.new("RGBA", (300, 300), (0, 0, 0, 0))
    cd = ImageDraw.Draw(cap)
    cd.rounded_rectangle([40, 95, 260, 205], radius=55, fill=(244, 241, 255, 255))
    # Left half rose
    mask = Image.new("L", (300, 300), 0)
    md = ImageDraw.Draw(mask)
    md.rounded_rectangle([40, 95, 260, 205], radius=55, fill=255)
    rose_half = Image.new("RGBA", (300, 300), (0, 0, 0, 0))
    rd = ImageDraw.Draw(rose_half)
    rd.rectangle([40, 95, 150, 205], fill=(255, 92, 138, 255))
    cap.paste(rose_half, (0, 0), mask)
    cd = ImageDraw.Draw(cap)
    cd.rounded_rectangle([68, 112, 232, 134], radius=11, fill=(255, 255, 255, 150))
    cap = cap.rotate(28, resample=Image.BICUBIC)
    pills.alpha_composite(cap, (cx1 - 150, cy1 - 150))

    # 3. Bottom-left: Periwinkle round tablet with score line
    r2 = comp_rects[2]
    cx2, cy2 = (r2[0] + r2[2]) // 2, (r2[1] + r2[3]) // 2
    pd.ellipse([cx2 - 74, cy2 - 74, cx2 + 74, cy2 + 74], fill=(142, 155, 255, 255), outline=(210, 220, 255, 160), width=5)
    pd.line([cx2 - 48, cy2 + 12, cx2 + 48, cy2 - 12], fill=(45, 55, 120, 145), width=8)
    pd.ellipse([cx2 - 46, cy2 - 52, cx2 + 8, cy2 - 14], fill=(255, 255, 255, 135))

    # 4. Bottom-right: Mint oval pill
    r3 = comp_rects[3]
    cx3, cy3 = (r3[0] + r3[2]) // 2, (r3[1] + r3[3]) // 2
    ov = Image.new("RGBA", (300, 300), (0, 0, 0, 0))
    od = ImageDraw.Draw(ov)
    od.ellipse([55, 98, 245, 202], fill=(76, 224, 168, 255), outline=(220, 255, 242, 170), width=5)
    od.ellipse([90, 114, 200, 142], fill=(255, 255, 255, 150))
    ov = ov.rotate(-22, resample=Image.BICUBIC)
    pills.alpha_composite(ov, (cx3 - 150, cy3 - 150))

    img = Image.alpha_composite(img, pills)

    # Top specular glass sheen across the case
    sheen = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    sd = ImageDraw.Draw(sheen)
    sd.rounded_rectangle([pad + 20, pad + 52, SIZE - pad - 20, pad + 210], radius=90, fill=(255, 255, 255, 36))
    # Subtle cyan accent highlight on top-left compartment ("today")
    sd.rounded_rectangle(comp_rects[0], radius=64, outline=(116, 219, 250, 210), width=7)
    sheen = sheen.filter(ImageFilter.GaussianBlur(radius=2))
    img = Image.alpha_composite(img, sheen)

    # Flatten to opaque RGB PNG (App Store / iOS icon requirement: no alpha channel)
    rgb = img.convert("RGB")
    rgb.save("/workspace/pill-case/PillCase/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png", "PNG")
    print("Saved AppIcon-1024.png")

if __name__ == "__main__":
    make_icon()
