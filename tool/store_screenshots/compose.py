"""Set the store typography and device frames around untouched Flutter captures."""

import argparse
import json
from dataclasses import dataclass
from pathlib import Path

from PIL import (
    Image,
    ImageChops,
    ImageDraw,
    ImageFilter,
    ImageFont,
    ImageOps,
    PngImagePlugin,
)


ROOT = Path(__file__).resolve().parents[2]
FONTS = ROOT / "assets/fonts"
RESAMPLE = Image.Resampling.LANCZOS


@dataclass(frozen=True)
class Slide:
    name: str
    headline: str
    subhead: str
    wash: str
    edge: str
    treatment: str


SLIDES = (
    Slide(
        "01-timeline",
        "Plan for serving time",
        "Pick a serving time and see when to start each dish.",
        "#ecdfcc",
        "#dcc6ac",
        "oval",
    ),
    Slide(
        "02-dishes",
        "Make room in the oven",
        "Share an oven between dishes at the same temperature.",
        "#e3e5d5",
        "#cdd1b9",
        "right",
    ),
    Slide(
        "03-cooking",
        "Know what’s next",
        "Follow the countdown to your next cooking step.",
        "#efd9c9",
        "#e3c2ad",
        "oval",
    ),
    Slide(
        "04-add-dish",
        "Set up each dish",
        "Choose a method, temperature and timings.",
        "#eee2c9",
        "#e0cdab",
        "left",
    ),
    Slide(
        "05-meals",
        "Keep your meals handy",
        "Save your menus and come back to them later.",
        "#e8e4d4",
        "#d5cfb8",
        "arch",
    ),
)


@dataclass(frozen=True)
class Layout:
    canvas: tuple[int, int]
    screen_width: int
    screen_top: int
    body_width: int
    corner: int
    title_top: int
    title_size: int
    subhead_top: int
    subhead_size: int
    rule_top: int
    copy_margin: int
    offset: int


LAYOUTS = {
    "ios-6.9": Layout(
        (1320, 2868), 1014, 510, 19, 111, 166, 111, 308, 41, 114, 108, 38
    ),
    "ios-6.5": Layout((1242, 2688), 952, 478, 18, 89, 154, 104, 286, 39, 105, 100, 32),
    "play": Layout((1080, 1920), 728, 252, 12, 52, 69, 86, 166, 32, 38, 83, 36),
    "ipad-13": Layout((2064, 2752), 1710, 365, 32, 39, 105, 139, 262, 48, 65, 158, 48),
}


def font(file, size, *, weight, optics=None):
    face = ImageFont.truetype(str(FONTS / file), size)
    settings = {b"Weight": weight}
    if optics is not None:
        settings[b"Optical Size"] = optics
        settings[b"Softness"] = 12
    face.set_variation_by_axes(
        [
            settings.get(axis["name"], axis["default"])
            for axis in face.get_variation_axes()
        ]
    )
    return face


def fitted(text, file, size, width, *, weight, optics=None):
    face = font(file, size, weight=weight, optics=optics)
    if face.getlength(text) > width:
        size = int(size * width / face.getlength(text))
        face = font(file, size, weight=weight, optics=optics)
    return face


def linen(layout, slide):
    width, height = layout.canvas
    canvas = Image.new("RGB", layout.canvas, "#fbf7ee")
    shape = Image.new("L", layout.canvas)
    draw = ImageDraw.Draw(shape)
    edge = Image.new("L", layout.canvas)
    outline = ImageDraw.Draw(edge)
    inset = round(width * 0.022)
    rule = max(1, width // 730)
    top = layout.screen_top + round(height * 0.077)

    if slide.treatment == "oval":
        bounds = (-width * 0.16, top, width * 1.16, height * 1.33)
        draw.ellipse(bounds, fill=255)
        outline.ellipse(
            (
                bounds[0] - inset,
                bounds[1] - inset,
                bounds[2] + inset,
                bounds[3] + inset,
            ),
            outline=255,
            width=rule,
        )
    else:
        left, right = {
            "right": (0.11, 1.13),
            "left": (-0.13, 0.89),
            "arch": (-0.02, 1.02),
        }[slide.treatment]
        radius = round(width * 0.34)
        bounds = (width * left, top, width * right, height + radius)
        draw.rounded_rectangle(bounds, radius, fill=255)
        outline.rounded_rectangle(
            (
                bounds[0] - inset,
                bounds[1] - inset,
                bounds[2] + inset,
                bounds[3] + inset,
            ),
            radius + inset,
            outline=255,
            width=rule,
        )

    vertical = Image.linear_gradient("L").resize(layout.canvas)
    wash = ImageOps.colorize(vertical, "#fbf7ee", slide.wash)
    canvas.paste(wash, mask=shape)
    canvas.paste(slide.edge, mask=ImageChops.multiply(edge, vertical))
    grain = Image.effect_noise(layout.canvas, 19).point(
        [round(128 + (value - 128) * 0.11) for value in range(256)]
    )
    return ImageChops.add(canvas, Image.merge("RGB", (grain,) * 3), offset=-128)


def copy(canvas, layout, slide):
    draw = ImageDraw.Draw(canvas)
    width = canvas.width - 2 * layout.copy_margin
    editorial = slide.treatment in ("right", "left")
    x = layout.copy_margin if editorial else canvas.width // 2
    mark = round(layout.canvas[0] * 0.053)
    start = x if editorial else x - mark // 2
    draw.rounded_rectangle(
        (
            start,
            layout.rule_top,
            start + mark,
            layout.rule_top + max(2, round(mark / 18)),
        ),
        radius=2,
        fill="#a63a24",
    )
    anchor = "lt" if editorial else "mt"
    heading = fitted(
        slide.headline, "Fraunces.ttf", layout.title_size, width, weight=630, optics=73
    )
    subhead = fitted(
        slide.subhead, "DMSans.ttf", layout.subhead_size, width, weight=540
    )
    draw.text(
        (x, layout.title_top),
        slide.headline,
        font=heading,
        anchor=anchor,
        fill="#263e31",
    )
    draw.text(
        (x, layout.subhead_top),
        slide.subhead,
        font=subhead,
        anchor=anchor,
        fill="#575043",
    )


def status_bar(screen, meta, device):
    """Draw only system chrome, entirely inside Flutter's safe insets."""
    width, height = screen.size
    scale = width / meta["logicalWidth"]
    center = meta["logicalWidth"] / 2
    top, bottom = meta["top"], meta["bottom"]
    foreground = "#faf9f4" if screen.getpixel((width // 5, 8))[0] < 175 else "#242722"
    nav_ink = (
        "#faf9f4" if screen.getpixel((width // 2, height - 8))[0] < 165 else "#242722"
    )
    draw = ImageDraw.Draw(screen)

    def coords(*numbers):
        return tuple(round(n * scale) for n in numbers)

    def pill(x0, y0, x1, y1, radius, fill):
        draw.rounded_rectangle(coords(x0, y0, x1, y1), round(radius * scale), fill=fill)

    if device == "ios-6.9":
        time_x, y, right, text_size = 55, 32, 36, 16
        pill(center - 62, 11, center + 62, 46, 18, "#0d0e10")
        draw.ellipse(coords(center + 41, 23, center + 52, 34), fill="#191d24")
        draw.ellipse(coords(center + 44, 26, center + 49, 31), fill="#131a27")
    elif device == "ios-6.5":
        time_x, y, right, text_size = 39, 21, 26, 15
        pill(center - 104, -17, center + 104, 29, 17, "#101113")
        pill(center - 18, 6, center + 19, 9, 1.5, "#292a2b")
        draw.ellipse(coords(center + 28, 5, center + 34, 11), fill="#21252e")
    elif device == "play":
        time_x, y, right, text_size = 23, top / 2, 24, 14
        draw.ellipse(
            coords(center - 5.7, y - 5.7, center + 5.7, y + 5.7), fill="#121418"
        )
        draw.ellipse(
            coords(center - 2.5, y - 2.5, center + 2.5, y + 2.5), fill="#202733"
        )
    else:
        time_x, y, right, text_size = 20, top / 2, 20, 13

    status_font = font("DMSans.ttf", round(text_size * scale), weight=700)
    draw.text(
        coords(time_x, y), meta["clock"], anchor="lm", font=status_font, fill=foreground
    )

    end = meta["logicalWidth"] - right
    if device == "play":
        # Android signal and battery, with the Pixel-style front camera above.
        draw.polygon(
            coords(end - 26, y + 5, end - 15, y - 6, end - 15, y + 5), fill=foreground
        )
        pill(end - 8, y - 6, end, y + 6, 1.3, foreground)
        pill(end - 5.7, y - 8, end - 2.3, y - 6, 0.7, foreground)
        wifi = end - 36
    else:
        signal = end - 62
        if device != "ipad-13":
            for index, bar in enumerate((4, 6.5, 9, 11)):
                x = signal + index * 4
                pill(x, y + 5 - bar, x + 2.7, y + 5, 0.8, foreground)
        draw.rounded_rectangle(
            coords(end - 26, y - 5.2, end - 2, y + 5.2),
            radius=round(3 * scale),
            outline=foreground,
            width=max(1, round(scale)),
        )
        pill(end - 24, y - 3.3, end - 5, y + 3.3, 1.5, foreground)
        pill(end - 1, y - 1.7, end + 0.5, y + 1.7, 0.6, foreground)
        wifi = end - 37

    for radius in (4, 7, 10):
        draw.arc(
            coords(wifi - radius, y + 4 - radius, wifi + radius, y + 4 + radius),
            224,
            316,
            fill=foreground,
            width=max(1, round(scale * 1.55)),
        )
    draw.ellipse(coords(wifi - 1.1, y + 2.5, wifi + 1.1, y + 4.7), fill=foreground)

    length = {"ios-6.9": 139, "ios-6.5": 134, "play": 108, "ipad-13": 130}[device]
    nav_y = height / scale - bottom * (0.28 if device.startswith("ios") else 0.39)
    pill(center - length / 2, nav_y - 2, center + length / 2, nav_y + 2, 2, nav_ink)


def rounded_mask(size, radius):
    # Supersample only the hardware edges. The Flutter PNG is resampled once.
    mask = Image.new("L", (size[0] * 2, size[1] * 2))
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, mask.width - 1, mask.height - 1),
        radius * 2,
        fill=255,
    )
    return mask.resize(size, RESAMPLE)


def silhouette(canvas, box, radius, opacity, blur, dy):
    x0, y0, x1, y1 = box
    mask = Image.new("L", canvas.size)
    ImageDraw.Draw(mask).rounded_rectangle(
        (x0, y0 + dy, x1, y1 + dy),
        radius,
        fill=opacity,
    )
    canvas.paste("#3a291c", mask=mask.filter(ImageFilter.GaussianBlur(blur)))


def frame(canvas, layout, slide, device, screen, meta):
    scale = layout.screen_width / meta["logicalWidth"]
    size = (layout.screen_width, round(meta["logicalHeight"] * scale))
    if screen.width < size[0] or screen.height < size[1]:
        raise ValueError(f"{device} {slide.name} would upscale Flutter pixels")
    screen = screen.resize(size, RESAMPLE)
    status_bar(screen, meta, device)

    shift = {"right": layout.offset, "left": -layout.offset}.get(slide.treatment, 0)
    x = (canvas.width - size[0]) // 2 + shift
    y = layout.screen_top
    rim = layout.body_width
    outer = (x - rim, y - rim, x + size[0] + rim, y + size[1] + rim)
    radius = layout.corner + rim
    if outer[1] < 0 or outer[3] >= canvas.height:
        raise ValueError(f"{device} frame lies outside the canvas")
    silhouette(canvas, outer, radius, 46, round(rim * 2.1), round(rim * 1.15))
    silhouette(canvas, outer, radius, 40, round(rim * 0.59), round(rim * 0.38))

    x0, y0, x1, y1 = outer
    case_size = (x1 - x0, y1 - y0)
    body = ImageOps.colorize(
        Image.linear_gradient("L").rotate(90, expand=True).resize(case_size),
        "#222323",
        "#474945" if device == "play" else "#565953",
    )
    canvas.paste(body, (x0, y0), rounded_mask(case_size, radius))
    draw = ImageDraw.Draw(canvas)
    edge = 2 if device == "play" else 3
    casing = (x0 + edge, y0 + edge, x1 - edge - 1, y1 - edge - 1)
    draw.rounded_rectangle(
        casing,
        radius - edge,
        fill="#111316",
        outline="#6a6c64" if device == "play" else "#73736b",
    )
    if device == "ipad-13":
        button_x = x1 - 1
        for top in (y0 + round(58 * scale), y0 + round(87 * scale)):
            draw.rounded_rectangle(
                (button_x, top, button_x + 4, top + round(23 * scale)),
                2,
                fill="#424440",
            )
        lens_x, lens_y = x1 - rim / 2, (y0 + y1) / 2
        draw.ellipse((lens_x - 5, lens_y - 5, lens_x + 5, lens_y + 5), fill="#282c32")
        draw.ellipse((lens_x - 2, lens_y - 2, lens_x + 2, lens_y + 2), fill="#3d4856")
    else:
        buttons = (
            ((x1 - 1, 106, 35), (x1 - 1, 155, 65))
            if device == "play"
            else (
                (x0 - 4, 111, 27),
                (x0 - 4, 152, 43),
                (x0 - 4, 205, 43),
                (x1 - 1, 169, 71),
            )
        )
        for side, start, length in buttons:
            top = round(y0 + start * scale)
            draw.rounded_rectangle(
                (side, top, side + 5, top + round(length * scale)),
                2,
                fill="#494b48",
            )
    canvas.paste(screen, (x, y), rounded_mask(size, layout.corner))


def compose(raw, output):
    for device, layout in LAYOUTS.items():
        destination = output / device
        destination.mkdir(parents=True, exist_ok=True)
        for slide in SLIDES:
            stem = raw / device / slide.name
            meta = json.loads(stem.with_suffix(".json").read_text())
            with Image.open(stem.with_suffix(".png")) as image:
                expected = (
                    round(meta["logicalWidth"] * meta["dpr"]),
                    round(meta["logicalHeight"] * meta["dpr"]),
                )
                if image.size != expected:
                    raise ValueError(f"{stem} has {image.size}, expected {expected}")
                if image.mode == "RGBA" and image.getchannel("A").getextrema() != (
                    255,
                    255,
                ):
                    raise ValueError(f"{stem} contains transparency")
                screen = image.convert("RGB")
            canvas = linen(layout, slide)
            copy(canvas, layout, slide)
            frame(canvas, layout, slide, device, screen, meta)
            pnginfo = PngImagePlugin.PngInfo()
            pnginfo.add(b"sRGB", b"\x00")
            canvas.save(
                destination / f"{slide.name}.png", pnginfo=pnginfo, optimize=True
            )


def verify(output):
    expected_names = {f"{slide.name}.png" for slide in SLIDES}
    for device, layout in LAYOUTS.items():
        folder = output / device
        if {path.name for path in folder.glob("*.png")} != expected_names:
            raise ValueError(f"{folder} does not contain the five expected screenshots")
        for name in sorted(expected_names):
            with Image.open(folder / name) as image:
                if (
                    image.format != "PNG"
                    or image.mode != "RGB"
                    or "transparency" in image.info
                    or image.size != layout.canvas
                ):
                    raise ValueError(f"Invalid store image {folder / name}")
                image.verify()
        print(
            f"{device}: {len(expected_names)} RGB PNGs, {layout.canvas[0]}×{layout.canvas[1]}"
        )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("raw", type=Path, nargs="?")
    parser.add_argument("output", type=Path)
    arguments = parser.parse_args()
    if arguments.raw is not None:
        compose(arguments.raw, arguments.output)
    verify(arguments.output)
