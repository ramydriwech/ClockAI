import asyncio
from pathlib import Path
from urllib.parse import unquote, urlparse

import boto3
from botocore.exceptions import BotoCoreError, ClientError

from app.core.config import Settings, get_settings


class StorageService:
    def __init__(self, settings: Settings | None = None) -> None:
        self.settings = settings or get_settings()
        self.local_root = Path("local_storage")
        self.local_root.mkdir(parents=True, exist_ok=True)

        self._use_s3 = bool(
            self.settings.aws_access_key_id
            and self.settings.aws_secret_access_key
            and self.settings.s3_bucket_name
        )

        self._s3_client = None
        if self._use_s3:
            self._s3_client = boto3.client(
                "s3",
                aws_access_key_id=self.settings.aws_access_key_id,
                aws_secret_access_key=self.settings.aws_secret_access_key,
                region_name=self.settings.aws_region,
            )

    async def upload_image(
        self,
        data: bytes,
        object_key: str,
        content_type: str = "image/jpeg",
    ) -> str:
        object_key = object_key.strip("/")
        if self._use_s3 and self._s3_client is not None:
            await asyncio.to_thread(
                self._s3_upload,
                data,
                object_key,
                content_type,
            )
            return self._build_s3_url(object_key)

        local_path = self.local_root / object_key
        local_path.parent.mkdir(parents=True, exist_ok=True)
        await asyncio.to_thread(local_path.write_bytes, data)
        return f"/static/{object_key}"

    async def download_image(self, object_key_or_url: str) -> bytes:
        object_key = self._extract_object_key(object_key_or_url)
        if self._use_s3 and self._s3_client is not None:
            return await asyncio.to_thread(self._s3_download, object_key)

        local_path = self.local_root / object_key
        if not local_path.exists():
            raise FileNotFoundError(f"Local object not found: {object_key}")
        return await asyncio.to_thread(local_path.read_bytes)

    def _s3_upload(self, data: bytes, object_key: str, content_type: str) -> None:
        try:
            self._s3_client.put_object(
                Bucket=self.settings.s3_bucket_name,
                Key=object_key,
                Body=data,
                ContentType=content_type,
            )
        except (BotoCoreError, ClientError) as exc:
            raise RuntimeError("S3 upload failed") from exc

    def _s3_download(self, object_key: str) -> bytes:
        try:
            response = self._s3_client.get_object(
                Bucket=self.settings.s3_bucket_name,
                Key=object_key,
            )
            return response["Body"].read()
        except (BotoCoreError, ClientError) as exc:
            raise RuntimeError("S3 download failed") from exc

    def _build_s3_url(self, object_key: str) -> str:
        if self.settings.s3_public_base_url:
            return f"{self.settings.s3_public_base_url.rstrip('/')}/{object_key}"
        return (
            f"https://{self.settings.s3_bucket_name}.s3."
            f"{self.settings.aws_region}.amazonaws.com/{object_key}"
        )

    def _extract_object_key(self, object_key_or_url: str) -> str:
        if object_key_or_url.startswith("http://") or object_key_or_url.startswith("https://"):
            parsed = urlparse(object_key_or_url)
            path = parsed.path.lstrip("/")
            bucket_prefix = f"{self.settings.s3_bucket_name}/"
            if path.startswith(bucket_prefix):
                path = path[len(bucket_prefix) :]
            return unquote(path)

        static_prefix = "/static/"
        if object_key_or_url.startswith(static_prefix):
            return object_key_or_url[len(static_prefix) :]

        return object_key_or_url.strip("/")
