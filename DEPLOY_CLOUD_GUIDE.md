# Deploy public web + shared database

Guide nay dung stack: **Vercel (frontend) + Render (backend) + Supabase Postgres (database)**.

## 1) Tao database tren Supabase

1. Tao project Supabase (region gan VN).
2. Vao `Project Settings > Database`, copy `Connection string` (URI).
3. Dat `sslmode=require` trong URI.

Vi du:

```text
postgresql://postgres:YOUR_PASS@db.xxx.supabase.co:5432/postgres?sslmode=require
```

## 2) Chay schema + seed len database cloud

Ban co 2 cach:

### Cach A: Dung SQL Editor cua Supabase
1. Mo file [gearbox_schema_postgres.sql](gearbox_schema_postgres.sql), copy va run.
2. Mo file [gearbox_seed_data.sql](gearbox_seed_data.sql), copy va run.

### Cach B: Dung endpoint bootstrap cua backend (sau khi deploy backend)
- Goi `POST /api/admin/bootstrap` mot lan.

## 3) Deploy backend len Render

1. Push source len GitHub.
2. Tren Render, tao `Blueprint` va tro vao file [backend/render.yaml](backend/render.yaml).
3. Set env vars:
- `DATABASE_URL`: chuoi Postgres tu Supabase
- `CORS_ORIGINS`: danh sach domain frontend, vi du
  `https://your-app.vercel.app,http://localhost:5500`
- `API_WRITE_KEY`: khoa bat buoc khi goi endpoint ghi `/api/calculation-runs`
- `ADMIN_BOOTSTRAP_TOKEN`: khoa cho endpoint khoi tao schema/seed
- `RATE_LIMIT_PER_MINUTE`: gioi han request theo IP+route (vi du `120`)
4. Deploy va test:
- `GET /health` => phai tra `{ "ok": true, ... }`

## 4) Deploy frontend len Vercel

1. Import repo vao Vercel.
2. Framework preset: `Other` (static).
3. Root folder: repository root.
4. Sau deploy, web se mo [gearbox_calculator_demo.html](gearbox_calculator_demo.html) nhờ [vercel.json](vercel.json).
5. Tao file `api_config.json` tu [api_config.example.json](api_config.example.json), doi `apiBase` thanh URL backend Render.

## 5) Cau hinh giao dien de goi backend

Tren trang web:
- `API base URL` = URL Render backend, vi du `https://gearbox-api.onrender.com`
- `API write key` = gia tri `API_WRITE_KEY` tren Render
- `Project code` = `GBX-001`
- `version_no` = `1`

Bam:
1. `Tinh bai toan`
2. `Save ket qua len cloud`
3. `Load report tu cloud`

Hoac dung script tao nhanh `api_config.json`:

PowerShell:

`scripts\\set_api_config.ps1 -ApiBase "https://gearbox-api.onrender.com"`

Sau do commit file `api_config.json` len repo va redeploy Vercel.

## 6) API co san

Backend file: [backend/app/main.py](backend/app/main.py)

- `GET /health`
- `GET /api/projects`
- `GET /api/sessions?project_code=GBX-001`
- `GET /api/report?project_code=GBX-001&version_no=1`
- `POST /api/calculation-runs`
- `POST /api/admin/bootstrap`

Ghi chu bao mat:
- `/api/calculation-runs` yeu cau header `x-api-key`.
- `/api/admin/bootstrap` yeu cau header `x-bootstrap-token`.

## 7) Chay local backend

```bash
cd backend
pip install -r requirements.txt
copy .env.example .env
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

## 8) Smoke test cloud sau deploy

PowerShell:

`scripts\\cloud_smoke_test.ps1 -ApiBase "https://gearbox-api.onrender.com" -ApiWriteKey "YOUR_API_WRITE_KEY"`

Script se:
- goi `/health`
- goi `/api/report`
- goi `/api/calculation-runs` voi payload test

## 9) Bao mat toi thieu

- Khong commit `.env`.
- Dung `DATABASE_URL` role co quyen toi thieu, khong dung superuser cho app lau dai.
- Chi cho phep `CORS_ORIGINS` dung domain that su can dung.
- Tat endpoint `/api/admin/bootstrap` sau khi setup xong (hoac bao ve bang auth).
