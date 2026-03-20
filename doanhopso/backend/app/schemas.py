from typing import Any

from pydantic import BaseModel, Field


class SaveRunItem(BaseModel):
    module: str = Field(..., description="One value from calc_module")
    input_payload: dict[str, Any] = Field(default_factory=dict)
    result_payload: dict[str, Any] = Field(default_factory=dict)


class SaveRunsRequest(BaseModel):
    project_code: str
    version_no: int = 1
    created_by: int | None = None
    note: str | None = None
    runs: list[SaveRunItem]


class SaveRunsResponse(BaseModel):
    session_id: int
    inserted_runs: int
    run_ids: list[int]
