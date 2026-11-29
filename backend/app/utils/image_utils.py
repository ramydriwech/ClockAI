import io

from PIL import Image, ImageOps, UnidentifiedImageError


def compress_scan_image(image_bytes: bytes, max_side: int, quality: int) -> bytes:
    try:
        image = Image.open(io.BytesIO(image_bytes))
    except UnidentifiedImageError as exc:
        raise ValueError("Uploaded file is not a valid image") from exc

    image = ImageOps.exif_transpose(image).convert("L")

    if max(image.size) > max_side:
        image.thumbnail((max_side, max_side))

    output = io.BytesIO()
    image.save(output, format="JPEG", quality=quality, optimize=True)
    return output.getvalue()
