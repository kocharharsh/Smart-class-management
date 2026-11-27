# AWS Deployment Guide (India Region — `ap-south-1` Mumbai)

This guide walks through deploying the **Smart Class Management & Timetable System** using **Architecture A** in AWS India (**Asia Pacific — Mumbai, `ap-south-1`**) across multiple Availability Zones (**`ap-south-1a`**, **`ap-south-1b`**, **`ap-south-1c`**).

---

## 1. Region & Availability Zone Selection

- **Primary Region**: `ap-south-1` (**Asia Pacific — Mumbai**)
  - *Why Mumbai over Hyderabad (`ap-south-2`)?* Mumbai (`ap-south-1`) has full service parity for AWS App Runner, ECS Fargate, RDS `db.t4g` instances, and ECR, plus the lowest latency across India.
- **Availability Zones (AZs)**:
  - **`ap-south-1a`** — Primary Private & Public Subnets (RDS Primary / Backend Tasks)
  - **`ap-south-1b`** — Secondary Private & Public Subnets (RDS Standby / Multi-AZ High Availability / Backend Tasks)
  - **`ap-south-1c`** — Optional 3rd AZ for extra container capacity
- **CloudFront Edge Locations**: Automatically serves Indian users from edge PoPs in Mumbai, New Delhi, Bengaluru, Chennai, Hyderabad, and Kolkata.
- **Important ACM Rule**: SSL certificates for **CloudFront** must be created in **`us-east-1` (N. Virginia)**, while all compute, storage, and database resources live in **`ap-south-1` (Mumbai)**.

---

## 2. Architecture Topology (`ap-south-1`)

```text
Users (India)
   │
   ├──► CloudFront CDN (Global Edge PoPs in India) ──► S3 Bucket (ap-south-1, Private + OAC)
   │       (React + Vite SPA)
   │
   └──► AWS App Runner (ap-south-1)
           │  (FastAPI Docker Container from ECR)
           │  [VPC Connector in ap-south-1a, ap-south-1b]
           ▼
        Amazon RDS PostgreSQL (ap-south-1a / ap-south-1b)
           (Private Subnets only, Port 5432)
```

---

## 3. Prerequisites

1. **AWS CLI v2** installed and configured for Mumbai:
   ```powershell
   aws configure
   # Default region name: ap-south-1
   # Default output format: json
   ```
2. **Docker Desktop** running locally (to build and push the backend image).
3. **PostgreSQL client (`psql` / `pg_dump`)** installed locally to migrate your schema and timetable data to RDS.

---

## 4. Step 1: VPC, Subnets & Security Groups (`ap-south-1`)

You can use the **Default VPC** in `ap-south-1` for quick setup, or create a dedicated VPC with isolated subnets:

### Option A: Quick Setup Using Default VPC
1. Open **AWS Console → VPC → Subnets** (ensure region is **Mumbai `ap-south-1`**).
2. Note down at least **two subnet IDs** in different AZs:
   - e.g., `subnet-xxxx` in **`ap-south-1a`**
   - e.g., `subnet-yyyy` in **`ap-south-1b`**
3. Create two **Security Groups** in **VPC → Security Groups**:
   - **`smart-class-backend-sg`**:
     - Inbound: None required for App Runner VPC Connector.
     - Outbound: Allow All Traffic (or TCP `5432` to `smart-class-rds-sg` + HTTPS `443`).
   - **`smart-class-rds-sg`**:
     - Inbound: **PostgreSQL (TCP `5432`)** — Source: **`smart-class-backend-sg`** (and temporarily your own IP `/32` during initial database migration, then remove your IP afterward).
     - Outbound: Allow All.

---

## 5. Step 2: Amazon RDS PostgreSQL (`ap-south-1a` & `ap-south-1b`)

1. Open **AWS Console → RDS → Subnet groups → Create DB subnet group**:
   - Name: `smart-class-db-subnet-group`
   - VPC: Your VPC in `ap-south-1`
   - Availability Zones: Select **`ap-south-1a`** and **`ap-south-1b`**
   - Subnets: Select the subnets for those two AZs.

2. **Create Database** (**RDS → Databases → Create database**):
   - Creation method: **Standard create**
   - Engine type: **PostgreSQL** (Version **16.x**)
   - Templates: **Free tier** (for `db.t4g.micro` single-AZ) or **Production** (for Multi-AZ across `ap-south-1a` & `ap-south-1b`)
   - DB instance identifier: `smart-class-db`
   - Master username: `postgres`
   - Master password: `<STRONG_PASSWORD>`
   - Instance configuration: `db.t4g.micro` (2 vCPU, 1 GB RAM — Free Tier eligible) or `db.t4g.small`
   - Storage: `20 GB` gp3
   - Connectivity:
     - Public access: **No** *(Recommended)* — or **Yes** temporarily just to push the initial dump from your local machine, then switch to **No**.
     - VPC security group: **`smart-class-rds-sg`**
     - Availability Zone: **`ap-south-1a`** (or Multi-AZ across `ap-south-1a` & `ap-south-1b`)
   - Additional configuration → Initial database name: **`Class_management`**

3. **Migrate Local Schema & Data to RDS**:
   Once RDS status is **Available**, copy its **Endpoint** (e.g., `smart-class-db.xxxxxx.ap-south-1.rds.amazonaws.com`).
   
   Export your local database (which already includes all timetables, electives, and cleaned lab slots):
   ```powershell
   # 1. Dump local database
   pg_dump -U postgres -d Class_management -F p -f backup_class_management.sql

   # 2. Restore into AWS RDS (Mumbai)
   psql -h smart-class-db.xxxxxx.ap-south-1.rds.amazonaws.com -U postgres -d Class_management -f backup_class_management.sql
   ```
   *(After migration succeeds, remove your local IP from `smart-class-rds-sg` and turn Public Access off if enabled).*

---

## 6. Step 3: Backend Containerization (Amazon ECR + AWS App Runner in `ap-south-1`)

The backend already includes [backend/Dockerfile](backend/Dockerfile), [backend/.dockerignore](backend/.dockerignore), `/health` endpoint, and dynamic `CORS_ORIGINS` in [backend/main.py](backend/main.py).

### 6.1 Push Docker Image to Amazon ECR (`ap-south-1`)
Run these commands from the project root (`d:\backend\Class manager`):

```powershell
$AWS_REGION = "ap-south-1"
$AWS_ACCOUNT_ID = (aws sts get-caller-identity --query Account --output text)
$ECR_URI = "$AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com/smart-class-backend"

# 1. Create ECR repository
aws ecr create-repository --repository-name smart-class-backend --region $AWS_REGION

# 2. Login Docker to ECR
aws ecr get-login-password --region $AWS_REGION | docker login --username AWS --password-stdin "$AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com"

# 3. Build & Push
docker build -t smart-class-backend ./backend
docker tag smart-class-backend:latest "${ECR_URI}:latest"
docker push "${ECR_URI}:latest"
```

### 6.2 Deploy on AWS App Runner (`ap-south-1`)
1. Open **AWS Console → App Runner** (in **Mumbai `ap-south-1`**) → **Create service**.
2. **Source**:
   - Repository type: **Container registry** → **Amazon ECR**
   - Container image URI: `<AWS_ACCOUNT_ID>.dkr.ecr.ap-south-1.amazonaws.com/smart-class-backend:latest`
   - Deployment trigger: **Automatic** (optional, redeploys on new ECR push)
   - ECR access role: Create new service role
3. **Configure service**:
   - Service name: `smart-class-backend`
   - Virtual CPU & Memory: `1 vCPU`, `2 GB` (or `0.5 vCPU`, `1 GB` for lower cost)
   - Port: **`8000`**
   - **Environment variables**:
     - `DATABASE_URL` = `postgresql://postgres:<STRONG_PASSWORD>@smart-class-db.xxxxxx.ap-south-1.rds.amazonaws.com:5432/Class_management`
     - `CORS_ORIGINS` = `https://<your-cloudfront-domain>.cloudfront.net` *(update this after Step 4)*
4. **Health check**:
   - Protocol: **HTTP**
   - Path: **`/health`**
5. **Networking**:
   - Outgoing network traffic: **Custom VPC**
   - Create **VPC Connector**:
     - VPC: Your `ap-south-1` VPC
     - Subnets: **`ap-south-1a`** and **`ap-south-1b`** subnets
     - Security Group: **`smart-class-backend-sg`**
6. Click **Create & deploy**. Once running, copy the **Default domain** (e.g. `https://xxxxxx.ap-south-1.awsapprunner.com`) and verify `https://xxxxxx.ap-south-1.awsapprunner.com/health` returns `{"status":"healthy"}`.

---

## 7. Step 4: Frontend Deployment (Amazon S3 + CloudFront)

### 7.1 Create Private S3 Bucket (`ap-south-1`)
```powershell
$BUCKET_NAME = "smart-class-frontend-india-prod" # must be globally unique
aws s3api create-bucket `
  --bucket $BUCKET_NAME `
  --region ap-south-1 `
  --create-bucket-configuration LocationConstraint=ap-south-1

# Block all public access
aws s3api put-public-access-block `
  --bucket $BUCKET_NAME `
  --public-access-block-configuration "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"
```

### 7.2 Build & Upload Vite Frontend
```powershell
cd frontend
$env:VITE_API_URL = "https://xxxxxx.ap-south-1.awsapprunner.com"
npm ci
npm run build

# Sync build to S3
aws s3 sync dist/ "s3://$BUCKET_NAME/" --delete --region ap-south-1
```

### 7.3 Create CloudFront Distribution
1. Open **AWS Console → CloudFront → Create distribution**.
2. **Origin**:
   - Origin domain: Select `smart-class-frontend-india-prod.s3.ap-south-1.amazonaws.com`
   - Origin access: **Origin access control settings (recommended)** → Create new OAC → Click **Copy policy** after creation and apply it to the S3 bucket permissions.
3. **Default cache behavior**:
   - Viewer protocol policy: **Redirect HTTP to HTTPS**
   - Allowed HTTP methods: `GET, HEAD, OPTIONS`
4. **Settings**:
   - Price class: **Use only North America, Europe, Asia, Middle East, and Africa** (Price Class 200 — covers all India Edge Locations while avoiding pricier regions) or **Use all edge locations**.
   - Default root object: **`index.html`**
5. **Configure SPA Routing (Error Pages)**:
   - Open the created distribution → **Error pages** tab → **Create custom error response**:
     - HTTP error code: **`403`** → Customize error response: **Yes** → Response page path: **`/index.html`** → HTTP Response code: **`200`**
     - HTTP error code: **`404`** → Customize error response: **Yes** → Response page path: **`/index.html`** → HTTP Response code: **`200`**
6. Copy the CloudFront Distribution Domain Name (e.g., `https://d123456789.cloudfront.net`).
7. Go back to **App Runner → `smart-class-backend` → Configuration** and update `CORS_ORIGINS` to include `https://d123456789.cloudfront.net`.

---

## 8. Step 5: Custom Domain & SSL (Optional)

If you have a custom domain (e.g., `timetable.mycollege.in`):
1. **Frontend SSL (CloudFront)**:
   - Switch AWS Console region to **`us-east-1` (N. Virginia)** → **ACM** → Request public certificate for `timetable.mycollege.in`.
   - Validate via DNS in Route 53.
   - Attach the certificate and add `timetable.mycollege.in` as an Alternate Domain Name (CNAME) in CloudFront.
2. **Backend SSL (App Runner)**:
   - In **Mumbai (`ap-south-1`) → App Runner → Custom domains** → Link `api.timetable.mycollege.in`. App Runner automatically provisions and validates the SSL certificate.
3. **Route 53**:
   - Create `A (Alias)` record for `timetable.mycollege.in` → CloudFront Distribution.
   - Create `CNAME` record for `api.timetable.mycollege.in` → App Runner default domain.

---

## 9. Deployment Verification Checklist

- [ ] `https://<app-runner-url>/health` returns `{"status": "healthy"}`
- [ ] `https://<app-runner-url>/timetable/3X1C?electives=UCS531` returns timetable JSON
- [ ] `https://<cloudfront-url>` loads the React app cleanly
- [ ] Refreshing `/rooms` or `/free-slots` directly in the browser does not return 404
- [ ] RDS `smart-class-rds-sg` only allows port `5432` from `smart-class-backend-sg`
