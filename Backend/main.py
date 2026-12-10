from fastapi import FastAPI

app = FastAPI(title="Korsansın")


@app.get("/saglik")
def saglik() -> dict[str, str]:
    return {"durum": "calisiyor"}
