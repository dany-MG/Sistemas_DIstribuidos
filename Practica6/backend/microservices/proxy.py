from typing import Optional
from fastapi import APIRouter, HTTPException, Request, Response
import httpx

from microservices.registry import (
    get_microservice_info,
    get_remote_microservice_url,
    is_service_enabled,
    record_service_call,
    require_service_active,
)

_HOP_BY_HOP_HEADERS = {
    "connection",
    "keep-alive",
    "proxy-authenticate",
    "proxy-authorization",
    "te",
    "trailers",
    "transfer-encoding",
    "upgrade",
    "content-encoding",
    "content-length",
}


def create_microservice_proxy_router(ms_id: str, remote_base_url: str) -> APIRouter:
    """
    Crea un APIRouter proxy asíncrono para delegar peticiones HTTP al contenedor
    independiente del microservicio manteniendo el patrón Bulkhead (HTTP 503).
    """
    proxy_router = APIRouter(tags=[f"Proxy Microservice: {ms_id}"])
    clean_base = remote_base_url.rstrip("/")

    async def _forward(request: Request, subpath: str = ""):
        clean_subpath = subpath.lstrip("/")
        if clean_subpath != "health":
            require_service_active(ms_id)
        elif not is_service_enabled(ms_id):
            raise HTTPException(status_code=503, detail=get_microservice_info(ms_id))

        target_url = f"{clean_base}/{clean_subpath}" if clean_subpath else clean_base
        body = await request.body()

        forward_headers = {}
        for header_name in ("content-type", "accept"):
            if header_name in request.headers:
                forward_headers[header_name] = request.headers[header_name]

        try:
            async with httpx.AsyncClient(timeout=25.0, follow_redirects=True) as client:
                upstream_resp = await client.request(
                    method=request.method,
                    url=target_url,
                    params=request.query_params,
                    content=body if body else None,
                    headers=forward_headers,
                )
        except httpx.RequestError as exc:
            record_service_call(ms_id, success=False)
            raise HTTPException(
                status_code=503,
                detail={
                    "error": "MICROSERVICE_UNAVAILABLE",
                    "ms_id": ms_id,
                    "remote_url": clean_base,
                    "message": (
                        f"El contenedor remoto de '{ms_id}' ({clean_base}) no responde: {str(exc)}. "
                        "El resto de microservicios continúa operando."
                    ),
                },
            )

        filtered_headers = {
            k: v
            for k, v in upstream_resp.headers.items()
            if k.lower() not in _HOP_BY_HOP_HEADERS
        }
        return Response(
            content=upstream_resp.content,
            status_code=upstream_resp.status_code,
            headers=filtered_headers,
            media_type=upstream_resp.headers.get("content-type"),
        )

    proxy_router.add_api_route(
        "",
        _forward,
        methods=["GET", "POST", "PUT", "DELETE", "PATCH"],
    )
    proxy_router.add_api_route(
        "/{subpath:path}",
        _forward,
        methods=["GET", "POST", "PUT", "DELETE", "PATCH"],
    )
    return proxy_router


def resolve_microservice_router(ms_id: str, local_router: APIRouter) -> APIRouter:
    """
    Si existe la variable de entorno MS_<ID>_URL apuntando a un contenedor remoto,
    devuelve el router proxy distribuido; de lo contrario conserva el router local en memoria.
    """
    remote_url: Optional[str] = get_remote_microservice_url(ms_id)
    if remote_url:
        return create_microservice_proxy_router(ms_id, remote_url)
    return local_router
