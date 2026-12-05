# Stark VMS — Vehicle Management API Documentation

**Base URL:** `http://localhost:9001/api`

---

## 1. Fields & Schema

### 1.1 Vehicle

| Field | Type | Required | Constraints / Default | Example |
| :--- | :--- | :--- | :--- | :--- |
| `id` | `Long` | Read-only | Auto-generated primary key | `1` |
| `vehicleNumber` | `String` | **Yes** | Unique, non-blank | `"DHA-METRO-GA-12-3456"` |
| `vehicleType` | `Enum` (`VehicleType`) | **Yes** | Non-null (`CAR`, `SUV`, `VAN`, `MICROBUS`, `BUS`, `TRUCK`, `PICKUP`, `MOTORCYCLE`) | `"CAR"` |
| `brand` | `String` | **Yes** | Non-blank | `"Toyota"` |
| `model` | `String` | **Yes** | Non-blank | `"Corolla"` |
| `manufacturingYear` | `Integer` | No | Nullable | `2023` |
| `color` | `String` | No | Nullable | `"Silver"` |
| `fuelType` | `Enum` (`FuelType`) | No | Nullable (`PETROL`, `DIESEL`, `OCTANE`, `CNG`, `LPG`, `HYBRID`, `ELECTRIC`) | `"HYBRID"` |
| `seatingCapacity` | `Integer` | No | Nullable | `5` |
| `currentOdometer` | `Integer` | No | Nullable, not negative. Kept on update when omitted; see below | `84500` |
| `hasPhoto` | `boolean` | Read-only | Whether a photo has been uploaded. Set only by the photo endpoints (section 2.16) | `true` |
| `photoUpdatedAt` | `LocalDateTime` | Read-only | When the photo was last replaced, or `null` when there is none | `"2026-12-05T10:00:00"` |
| `driverId` | `Long` | Read-only | The assigned driver, or `null`. Changed only through section 2.12 / 2.13 | `7` |
| `driverName` | `String` | No | Mirrors the assigned driver; free text while none is assigned | `"Rahim Uddin"` |
| `driverPhone` | `String` | No | Mirrors the assigned driver; free text while none is assigned | `"+8801711000000"` |
| `status` | `Enum` (`VehicleStatus`) | No | Defaults to `"AVAILABLE"` on create, kept on update when omitted. Changes obey the transition rules in section 2.19 (`AVAILABLE`, `IN_USE`, `MAINTENANCE`, `INACTIVE`) | `"AVAILABLE"` |
| `createdAt` | `LocalDateTime` | Read-only | Auto-set on creation | `"2026-11-12T09:00:00"` |
| `updatedAt` | `LocalDateTime` | Read-only | Auto-updated on save | `"2026-11-12T09:00:00"` |

---

**The odometer only moves forward - but by which route matters.**
`currentOdometer` is how far the vehicle has run, in kilometres, and `null` means
no reading has ever been taken (not zero).

It is kept up to date from two directions:

| Route | Effect |
| :--- | :--- |
| Recording or correcting a service with an `odometerReading` (sections 2.30, 2.31) | Moves the vehicle's reading **forward only**. A reading at or below the current one is kept on the service and changes the vehicle not at all |
| `POST` or `PUT /api/vehicles/{id}` with `currentOdometer` | Sets it to exactly that, even if lower |

Services are often entered out of order - a workshop slip from three months ago
gets typed in today - so treating the latest entry as the current reading would
rewind the vehicle. Hence forward-only from that direction. But a mistyped reading
(850000 for 85000) has to be correctable, or the figure stays wrong forever, so the
vehicle's own endpoint accepts a lower number as a deliberate correction.

**Omitting it on update keeps the stored value**, exactly as `status` does. A
client that does not know about the field - or a form that does not include it -
must not be able to erase a recorded odometer by sending an otherwise ordinary
update. There is therefore no way to set it back to `null`: a reading that was
taken can be corrected, not un-taken.

It is also sortable (`sortBy=currentOdometer`), which answers "which vehicle has
run the most"; vehicles with no reading sort last in both directions.

Deleting a service record does **not** lower the vehicle's reading. The distance
was covered whether or not the paperwork survives; correct the vehicle instead.

### 1.2 Driver

| Field | Type | Required | Constraints / Default | Example |
| :--- | :--- | :--- | :--- | :--- |
| `id` | `Long` | Read-only | Auto-generated primary key | `1` |
| `fullName` | `String` | **Yes** | Non-blank | `"Rahim Uddin"` |
| `phone` | `String` | **Yes** | Unique (case-insensitive), non-blank | `"+8801711000000"` |
| `licenceNumber` | `String` | **Yes** | Unique (case-insensitive), non-blank | `"DK-2019-0098765"` |
| `licenceExpiryDate` | `LocalDate` | No | Nullable | `"2030-12-31"` |
| `licenceExpiryStatus` | `Enum` (`DocumentExpiryStatus`) | Read-only | Derived from `licenceExpiryDate`, never stored (`NO_EXPIRY`, `VALID`, `EXPIRING_SOON`, `EXPIRED`) | `"VALID"` |
| `daysUntilLicenceExpiry` | `Long` | Read-only | Days from today to `licenceExpiryDate`; negative once lapsed, `null` with no date | `1000` |
| `nationalId` | `String` | No | Nullable | `"1990123456789"` |
| `dateOfBirth` | `LocalDate` | No | Nullable | `"1990-05-17"` |
| `email` | `String` | No | Nullable, must be a valid address | `"rahim.uddin@example.com"` |
| `address` | `String` | No | Nullable | `"House 12, Road 5, Dhanmondi, Dhaka"` |
| `joiningDate` | `LocalDate` | No | Nullable | `"2021-03-01"` |
| `hasPhoto` | `boolean` | Read-only | Whether a photo has been uploaded. Set only by the photo endpoints (section 2.17) | `true` |
| `photoUpdatedAt` | `LocalDateTime` | Read-only | When the photo was last replaced, or `null` when there is none | `"2026-12-05T10:00:00"` |
| `status` | `Enum` (`DriverStatus`) | No | Defaults to `"ACTIVE"` on create, kept on update when omitted. Only an `ACTIVE` driver with an unexpired licence may be assigned to a vehicle (`ACTIVE`, `INACTIVE`, `ON_LEAVE`, `SUSPENDED`) | `"ACTIVE"` |
| `createdAt` | `LocalDateTime` | Read-only | Auto-set on creation | `"2026-12-04T09:00:00"` |
| `updatedAt` | `LocalDateTime` | Read-only | Auto-updated on save | `"2026-12-04T09:00:00"` |

A driver licence is a dated paper like any other, so it reports the same
`DocumentExpiryStatus` a vehicle document does (section 1.3) and honours the same
warning window, `app.documents.expiry-warning-days` (section 4). One window keeps
the whole application's idea of "expiring soon" in step: a licence and an
insurance paper cannot be judged by different calendars.

### 1.3 Vehicle Document

| Field | Type | Required | Constraints / Default | Example |
| :--- | :--- | :--- | :--- | :--- |
| `id` | `Long` | Read-only | Auto-generated primary key | `5` |
| `vehicleId` | `Long` | Read-only | The owning vehicle, taken from the path | `1` |
| `vehicleNumber` | `String` | Read-only | The owning vehicle's number, so a fleet-wide list needs no second lookup | `"DHA-METRO-GA-12-3456"` |
| `documentType` | `Enum` (`DocumentType`) | **Yes** | `REGISTRATION`, `TAX_TOKEN`, `INSURANCE`, `FITNESS_CERTIFICATE`, `ROUTE_PERMIT`, `OTHER` | `"INSURANCE"` |
| `documentNumber` | `String` | No | Nullable | `"INS-2026-0001"` |
| `issueDate` | `LocalDate` | No | Nullable | `"2026-01-01"` |
| `expiryDate` | `LocalDate` | No | Nullable; null means the paper does not expire | `"2027-01-01"` |
| `expiryStatus` | `Enum` (`DocumentExpiryStatus`) | Read-only | Derived on every read: `NO_EXPIRY`, `VALID`, `EXPIRING_SOON`, `EXPIRED` | `"EXPIRING_SOON"` |
| `daysUntilExpiry` | `Long` | Read-only | Days from today to `expiryDate`; negative once past, `null` when there is no expiry date | `16` |
| `fileName` | `String` | Read-only | Taken from the upload, stripped of any directory part | `"insurance.pdf"` |
| `contentType` | `String` | Read-only | Taken from the upload | `"application/pdf"` |
| `fileSize` | `Long` | Read-only | Bytes | `24576` |
| `notes` | `String` | No | Nullable | `"Comprehensive cover"` |
| `archived` | `boolean` | Read-only | True once a renewal has replaced this paper | `false` |
| `supersededById` | `Long` | Read-only | The document that replaced this one, or `null` while it is current | `null` |
| `uploadedAt` | `LocalDateTime` | Read-only | Auto-set on upload | `"2026-12-04T09:00:00"` |
| `updatedAt` | `LocalDateTime` | Read-only | Auto-updated on save | `"2026-12-04T09:00:00"` |

**Current papers and the archive.** A vehicle may hold several documents of the
same type, because renewing a policy adds a document rather than overwriting one -
the old paper is kept. What tells them apart is `supersededById`: a document with
it null is the *current* paper of its kind, and one with it set has been replaced
and is *archived*.

This matters for more than tidiness. An insurance that lapsed and was renewed last
week is history, not a problem, but something has to say so - otherwise the fleet's
`expired` count can never fall however promptly the paperwork is renewed, and the
list of papers needing attention keeps naming one that was already dealt with.
So:

* Every document list returns the current papers, and `archived=true` returns the
  archive instead (sections 2.20 and 2.27).
* The dashboard's document counts are of current papers only, with the replaced
  ones reported separately as `archived` (section 2.34).
* An archived document still reports its real `expiryStatus`. It did lapse; it is
  simply no longer being asked about.

Renewing is a single request, section 2.23. Nothing is ever archived as a
side effect of an ordinary upload: uploading a second insurance without renewing
leaves both current, which is right when a vehicle genuinely carries two.

**Expiry is never stored.** A document that was `VALID` yesterday is
`EXPIRING_SOON` today without anything having written to it, so a stored column
would be wrong the moment nobody updated it. `expiryStatus` and `daysUntilExpiry`
are computed from `expiryDate` against the current date on every read.

| Status | Meaning |
| :--- | :--- |
| `NO_EXPIRY` | No `expiryDate`; the paper cannot lapse |
| `VALID` | Expires beyond the warning window |
| `EXPIRING_SOON` | Expires today, or within the warning window |
| `EXPIRED` | The expiry date has passed |

The expiry date is the last valid day, so a document expiring **today** is
`EXPIRING_SOON` with `daysUntilExpiry` of `0`, not `EXPIRED`. The warning window
is `app.documents.expiry-warning-days`, 30 days by default; see section 4.

### 1.4 Maintenance Record

| Field | Type | Required | Constraints / Default | Example |
| :--- | :--- | :--- | :--- | :--- |
| `id` | `Long` | Read-only | Auto-generated primary key | `3` |
| `vehicleId` | `Long` | Read-only | The vehicle the work was done to, taken from the path | `1` |
| `vehicleNumber` | `String` | Read-only | That vehicle's number | `"DHA-METRO-GA-12-3456"` |
| `serviceDate` | `LocalDate` | **Yes** | The day the work was done | `"2026-11-20"` |
| `maintenanceType` | `Enum` (`MaintenanceType`) | **Yes** | `ROUTINE_SERVICE`, `OIL_CHANGE`, `TYRE_CHANGE`, `BRAKE_SERVICE`, `ENGINE_REPAIR`, `BODY_REPAIR`, `ELECTRICAL`, `AC_SERVICE`, `INSPECTION`, `ACCIDENT_REPAIR`, `OTHER` | `"OIL_CHANGE"` |
| `cost` | `BigDecimal` | No | Nullable, not negative; `numeric(12,2)` | `4500.00` |
| `workshopName` | `String` | No | The workshop or vendor | `"Navana Workshop, Tejgaon"` |
| `workshopContact` | `String` | No | Nullable | `"+8801711222333"` |
| `odometerReading` | `Integer` | No | Nullable, not negative | `84500` |
| `nextServiceDate` | `LocalDate` | No | Nullable, not before `serviceDate` | `"2027-05-20"` |
| `notes` | `String` | No | Up to 1000 characters | `"Engine oil and filter replaced"` |
| `createdAt` | `LocalDateTime` | Read-only | Auto-set on creation | `"2026-12-04T09:00:00"` |
| `updatedAt` | `LocalDateTime` | Read-only | Auto-updated on save | `"2026-12-04T09:00:00"` |

A record is never replaced by a later service, so a vehicle's rows **are** its
maintenance history. `cost` is a `BigDecimal` stored as `numeric(12,2)`, never a
floating point type, so `8200.50` comes back as `8200.50`.

---

### 1.5 Driver Assignment

One spell of a driver holding a vehicle. Rows are written only as a consequence of
assigning and releasing a driver, and are never edited.

| Field | Type | Required | Constraints / Default | Example |
| :--- | :--- | :--- | :--- | :--- |
| `id` | `Long` | Read-only | Auto-generated primary key | `9` |
| `vehicleId` | `Long` | Read-only | The vehicle held | `1` |
| `vehicleNumber` | `String` | Read-only | Its number, so a list needs no second lookup | `"DHA-METRO-GA-12-3456"` |
| `driverId` | `Long` | Read-only | The driver, or `null` once that driver record has been deleted | `5` |
| `driverName` | `String` | Read-only | The driver's name **as it was at the time**; always present | `"Rahim Uddin"` |
| `assignedAt` | `LocalDateTime` | Read-only | When the spell began | `"2026-11-20T09:00:00"` |
| `releasedAt` | `LocalDateTime` | Read-only | When it ended; `null` while it is the current assignment | `null` |
| `active` | `boolean` | Read-only | True for the spell still running | `true` |
| `days` | `Long` | Read-only | From the start to the release, or to now while still open | `15` |

**There is no endpoint that creates, edits or deletes a spell.** A record that can
be rewritten is not a record, and the value of this table is that it can be
trusted when someone asks who was driving on the day of an accident or a fine.
Spells appear and close as a side effect of sections 2.12 and 2.13:

| Action | Effect on the history |
| :--- | :--- |
| Assigning a driver to a vehicle with none | Opens a spell |
| Assigning a different driver | Closes the running spell, opens a new one |
| Assigning the driver who already holds it | **Nothing.** That call is a no-op, so cutting the spell in two would make one continuous stretch of driving read as a change of hands |
| Releasing the driver | Closes the running spell |
| Deleting the vehicle | Deletes its spells, as it does its documents and maintenance |
| Deleting the driver | **Keeps** the spells, clearing `driverId` and leaving `driverName` |

That last row is the one worth dwelling on. A driver who has held a vehicle cannot
be deleted while they still hold it (section 2.11), but once released they can be -
and erasing which vehicles they drove, or refusing to delete them ever again, are
both wrong. So the reference goes and the recorded name stays: the history remains
readable, and `search` still finds those spells by name even though no driver row
exists any more.

The name is a snapshot for a second reason: renaming a driver must not quietly
rewrite what the history says about a spell from years ago.

A vehicle assigned before this history existed has no open spell, so releasing it
records nothing. The history begins where it begins.

### 1.6 Photos

A vehicle has at most one photo, and so does a driver. Not a gallery: what a
fleet screen needs is one picture to recognise the thing by, and a list of
several would have to be ordered, captioned and chosen from for no gain.

The bytes are **not** part of the vehicle or driver JSON. They live in their own
tables, keyed by the owner's id, and are fetched from the photo endpoint; the
owner's JSON carries only `hasPhoto` and `photoUpdatedAt`. A base64 photo inside
every row of a list would multiply the size of a page by an order of magnitude
for a thumbnail the client may not even draw.

`photoUpdatedAt` is there for one practical reason: the photo's address never
changes, so a client that caches it by URL would keep showing the old picture
after a replacement. Appending the stamp - `/api/vehicles/1/photo?v=2026-12-05T10:00:00`
- gives each version its own address. The server ignores the parameter; it is
for the client's own cache. The value is stored to microseconds, so the stamp an
upload returns is exactly the one every later read reports.

| Limit | Value | Where it comes from |
| :--- | :--- | :--- |
| Size | 2 MB | `app.photos.max-file-size` (section 4) |
| Types | `image/jpeg`, `image/png`, `image/webp` | `app.photos.allowed-content-types` |

These are **not** the document limits. A document may be a PDF and may be 5 MB;
a photo may be neither. Sharing one setting between them would mean a PDF could
be uploaded as a vehicle's photograph. Both pairs are reported by
`GET /api/meta` (section 2.36) so a client can check an upload before sending it.

Deleting a vehicle or a driver deletes its photo. Deleting the photo leaves the
vehicle or driver untouched.

### 1.7 Alerts

An alert is not a stored thing. It is a fact about today's date and a date in
the data: a paper that has lapsed, a licence that is about to, a service that is
overdue. The moment the paper is renewed or the service recorded, the alert is
gone - nothing has to go round clearing them, because there was never a row to
clear. This is why there is no acknowledge or dismiss: a dismissed alert would
hide a problem that still exists, and the next read would have to decide whether
to believe the dismissal or the dates.

| Field | Type | Description | Example |
| :--- | :--- | :--- | :--- |
| `type` | `Enum` (`AlertType`) | What kind of problem (`DOCUMENT_EXPIRED`, `DOCUMENT_EXPIRING`, `LICENCE_EXPIRED`, `LICENCE_EXPIRING`, `MAINTENANCE_OVERDUE`, `MAINTENANCE_DUE`) | `"DOCUMENT_EXPIRED"` |
| `severity` | `Enum` (`AlertSeverity`) | `CRITICAL` once the date has passed, `WARNING` while it is ahead | `"CRITICAL"` |
| `vehicleId` | `Long` | The vehicle concerned, or `null` for a driver nobody has given one | `1` |
| `vehicleNumber` | `String` | Its number, so a row needs no second request | `"DHA-METRO-GA-12-3456"` |
| `driverId` | `Long` | The driver concerned, or `null` when no driver is involved | `7` |
| `driverName` | `String` | Their name | `"Rahim Uddin"` |
| `referenceId` | `Long` | The document or maintenance record the alert is about; `null` for a licence | `5` |
| `referenceType` | `String` | That row's own type - a `DocumentType` or a `MaintenanceType` - as its enum name; `null` for a licence | `"INSURANCE"` |
| `dueDate` | `LocalDate` | The date in question: an expiry date, or a next service date | `"2026-11-01"` |
| `daysRemaining` | `Long` | Days from today to `dueDate`; negative once passed | `-34` |

**Two severities, not five.** The only distinction that changes what anyone does
is whether the date has already passed. The boundary is the one
`DocumentExpiryStatus` uses: the due date itself is still today's business, so a
paper expiring today is a `WARNING`, and yesterday's is `CRITICAL`.

**No message text.** The server does not say "Insurance expired 34 days ago".
Wording an alert is presentation, exactly as turning `AC_SERVICE` into words is,
and this API leaves that to the client throughout (see section 2.36). What is
here is everything a sentence needs: the kind, the urgency, who it is about, the
date and the number of days. One `daysRemaining` renders both "14 days left" and
"34 days overdue".

**A licence alert names the vehicle, when there is one.** A lapsed licence is
paperwork while the driver is idle. While they are holding a vehicle it means
that vehicle is on the road with nobody licensed to drive it - and this is a real
case, because section 2.12 refuses to *assign* a driver with an expired licence
but a licence can lapse the day after it was assigned. Likewise a document alert
names whoever is driving on that paper.

**What is left out, and why:**

| Not reported | Why |
| :--- | :--- |
| Archived documents | A renewed paper did expire, but it is not a problem any more. An alert nobody can clear is an alert everybody learns to ignore |
| Papers and licences with no expiry date | They never lapse |
| Services with no `nextServiceDate` | No plan was made, so nothing is due |
| Every past `nextServiceDate` of a vehicle | Only the plan from the vehicle's **most recent** service counts. A next service date is a plan made at the last service; once the vehicle has been serviced again the old plan is history. Without this, a vehicle serviced monthly would report every past plan as overdue for ever |
| A vehicle sitting in `MAINTENANCE` for weeks | Nothing records *when* the status changed, so the age of a status cannot be computed. Reporting it from `updatedAt` would make any edit look like a fresh move |

The windows are not the feed's own: paperwork uses
`app.documents.expiry-warning-days` and services the same 30 days
`dueInNext30Days` uses, so the figures on the dashboard and the length of the
list behind them cannot disagree.

## 2. API Endpoints

Every endpoint below requires authentication. Send the JWT from
`POST /api/auth/login`, or from `POST /api/auth/register`, as
`Authorization: Bearer <token>`; without it every request returns `401`. Those
two endpoints and `/actuator/health` are the only ones that answer without a
token. See section 7.

**List conventions.** Every list endpoint is handled entirely on the server:
searching, filtering, sorting and paging are query parameters, never work the
client is expected to do. They share the same spelling.

| Parameter | Default | Meaning |
| :--- | :--- | :--- |
| `page` | `0` | Zero-based page index |
| `size` | `10` | Items per page, `1`–`100` |
| `search` | — | Case-insensitive substring, matched against several fields at once; which fields is listed per endpoint |
| `sortBy` | `id` | Field to order by, from that endpoint's allow-list |
| `sortDir` | `desc` | `asc` or `desc` |

Filters are named after the field they narrow (`status`, `vehicleType`, …) and
combine with `AND`; `search` combines with `OR` across its own fields. An absent
or blank parameter narrows nothing, so `GET /api/vehicles` still returns
everything, newest first.

The response shape never changes: `PagedResponse` carries `content`, `hasNext`
and `totalElements` whether or not a query narrowed it, and `totalElements` counts
the matches rather than the table.

A parameter that cannot be honoured is a `400`, never a silently ignored value:
an unknown `sortBy`, a `sortDir` that is not `asc`/`desc`, a `size` above `100`,
a negative `page`, or a filter value that is not a member of its enum. Each
message lists what was allowed.

### 2.1 Get Paginated Vehicles
* **Method:** `GET`
* **Endpoint:** `/api/vehicles?page=0&size=10`
* **Query Parameters:** the shared `page`, `size`, `search`, `sortBy`, `sortDir`
  above, plus the filters below.

| Filter | Values |
| :--- | :--- |
| `status` | `AVAILABLE`, `IN_USE`, `MAINTENANCE`, `INACTIVE` |
| `vehicleType` | `CAR`, `SUV`, `VAN`, `MICROBUS`, `BUS`, `TRUCK`, `PICKUP`, `MOTORCYCLE` |
| `fuelType` | `PETROL`, `DIESEL`, `OCTANE`, `CNG`, `LPG`, `HYBRID`, `ELECTRIC` |
| `driverId` | A driver id; returns the one vehicle that driver holds, if any |
| `assigned` | `true` for vehicles that have a driver, `false` for those that do not |

`assigned` is the list behind the dashboard's `vehicles.withDriver` and
`vehicles.withoutDriver` counts (section 2.34). Omitting it does not narrow
anything, which is not the same as `assigned=false`.

`search` looks through `vehicleNumber`, `brand`, `model`, `color`, `driverName`
and `driverPhone`. Vehicle number is listed first because it is the field this
search exists for: `search=GA-11` finds `DHA-METRO-GA-11-1111`.

`sortBy` accepts `id`, `vehicleNumber`, `vehicleType`, `brand`, `model`,
`manufacturingYear`, `fuelType`, `seatingCapacity`, `currentOdometer`, `driverName`,
`status`,
`createdAt`, `updatedAt`.

Examples:

```
GET /api/vehicles?search=toyota
GET /api/vehicles?vehicleType=CAR&status=AVAILABLE
GET /api/vehicles?fuelType=DIESEL&search=METRO
GET /api/vehicles?sortBy=vehicleNumber&sortDir=asc&page=0&size=20
GET /api/vehicles?assigned=false
GET /api/vehicles?driverId=7
```

#### Success Response (`200 OK`)
```json
{
  "content": [
    {
      "id": 1,
      "vehicleNumber": "DHA-METRO-GA-12-3456",
      "vehicleType": "CAR",
      "brand": "Toyota",
      "model": "Corolla",
      "manufacturingYear": 2023,
      "color": "Silver",
      "fuelType": "HYBRID",
      "seatingCapacity": 5,
      "currentOdometer": 84500,
      "hasPhoto": true,
      "photoUpdatedAt": "2026-12-05T10:00:00",
      "driverId": null,
      "driverName": "Rahim Uddin",
      "driverPhone": "+8801711000000",
      "status": "AVAILABLE",
      "createdAt": "2026-11-12T09:00:00",
      "updatedAt": "2026-11-12T09:00:00"
    }
  ],
  "hasNext": false,
  "totalElements": 1
}
```

---

### 2.2 Get Single Vehicle by ID
* **Method:** `GET`
* **Endpoint:** `/api/vehicles/{id}`

#### Success Response (`200 OK`)
```json
{
  "id": 1,
  "vehicleNumber": "DHA-METRO-GA-12-3456",
  "vehicleType": "CAR",
  "brand": "Toyota",
  "model": "Corolla",
  "manufacturingYear": 2023,
  "color": "Silver",
  "fuelType": "HYBRID",
  "seatingCapacity": 5,
  "currentOdometer": 84500,
  "hasPhoto": true,
  "photoUpdatedAt": "2026-12-05T10:00:00",
  "driverId": null,
  "driverName": "Rahim Uddin",
  "driverPhone": "+8801711000000",
  "status": "AVAILABLE",
  "createdAt": "2026-11-12T09:00:00",
  "updatedAt": "2026-11-12T09:00:00"
}
```

#### Not Found Response (`404 Not Found`)
```json
{
  "timestamp": "2026-11-12T09:00:00",
  "status": 404,
  "error": "Not Found",
  "message": "Vehicle not found with id: 99"
}
```

> **Note.** For a detail screen, `GET /api/vehicles/{id}/overview` (section 2.3)
> returns this same vehicle together with its driver, papers, services, history
> and alerts in one request.

---

### 2.3 Vehicle Overview
* **Method:** `GET`
* **Endpoint:** `/api/vehicles/{vehicleId}/overview`

Everything a vehicle's own screen shows, in one request: the vehicle, its driver,
its papers, its services, its history of hands, and the alerts against it. The
screen otherwise needs six requests whose answers arrive at different moments.

**It replaces nothing.** A screen that needs the paged document list or the whole
maintenance history still asks for those; this is what a detail view opens with.

**Nothing in it is new.** Every nested object is the record the dedicated
endpoint returns - the same vehicle as section 2.2, the same driver as 2.8, the
same document as 2.21, the same maintenance record as 2.29, the same spell as
2.15, the same alert as 2.35 - so a client renders them with the code it already
has, and no field exists in two versions that could come to disagree.

#### Success Response (`200 OK`)
```json
{
  "asOf": "2026-12-05",
  "vehicle": { "id": 1, "vehicleNumber": "DHA-METRO-GA-12-3456", "...": "as section 2.2" },
  "driver": { "id": 7, "fullName": "Rahim Uddin", "...": "as section 2.8" },
  "documents": {
    "total": 4,
    "expired": 1,
    "expiringSoon": 1,
    "valid": 1,
    "noExpiry": 1,
    "archived": 2,
    "warningDays": 30,
    "nextToExpire": { "id": 5, "documentType": "INSURANCE", "...": "as section 2.21" }
  },
  "maintenance": {
    "totalRecords": 6,
    "totalCost": 18500.50,
    "lastService": { "id": 12, "serviceDate": "2026-11-30", "...": "as section 2.29" },
    "nextServiceDate": "2026-12-30",
    "daysUntilNextService": 25
  },
  "assignments": {
    "total": 3,
    "current": { "id": 9, "driverName": "Rahim Uddin", "...": "as section 2.15" }
  },
  "alerts": [
    { "type": "DOCUMENT_EXPIRED", "severity": "CRITICAL", "...": "as section 2.35" }
  ]
}
```

| Field | Meaning |
| :--- | :--- |
| `asOf` | The date every section was judged against, read once per request so the licence, the papers and the services all describe the same day |
| `driver` | The whole driver, licence status included, or `null` when nobody is assigned |
| `documents.total` | The vehicle's **current** papers. `expired + expiringSoon + valid + noExpiry` equals it |
| `documents.archived` | Papers a renewal replaced; counted, but not part of `total` - as on the dashboard |
| `documents.nextToExpire` | The soonest to lapse of the dated papers, **expired ones included**: one that lapsed last month is more urgent than one lapsing next week, and a screen shows one line. `null` when no paper has an expiry date |
| `maintenance.totalCost` | Every service ever recorded on this vehicle, summed |
| `maintenance.lastService` | The most recent service, or `null` if it has never had one |
| `maintenance.nextServiceDate` | The plan made at **that** service only. An older record's plan was superseded by the service that came after it - the rule in section 1.7 |
| `maintenance.daysUntilNextService` | Negative once overdue; `null` when no plan was made |
| `assignments.total` | Spells in this vehicle's history, the open one included |
| `assignments.current` | The spell still running, or `null` when nobody is holding it |
| `alerts` | This vehicle's share of section 2.35, worst first - **including the licence of whoever is holding it**, which belongs to the driver but is the vehicle's problem |

The alerts are the fleet feed narrowed to this vehicle, not computed again. That
is deliberate: a second, vehicle-scoped definition of an alert is exactly where
this screen would start disagreeing with the dashboard - over an archived paper,
a superseded service plan, or the driver's licence.

#### Error Responses
| Condition | Response |
| :--- | :--- |
| No such vehicle | `404` |
| `POST`, `PUT` or `DELETE` on this path | `405` |
| Missing or invalid token | `401` |

---

### 2.4 Create Vehicle
* **Method:** `POST`
* **Endpoint:** `/api/vehicles`
* **Headers:** `Content-Type: application/json`

#### Example Request Body
```json
{
  "vehicleNumber": "DHA-METRO-GA-12-3456",
  "vehicleType": "CAR",
  "brand": "Toyota",
  "model": "Corolla",
  "manufacturingYear": 2023,
  "color": "Silver",
  "fuelType": "HYBRID",
  "seatingCapacity": 5,
  "currentOdometer": 84500,
  "hasPhoto": true,
  "photoUpdatedAt": "2026-12-05T10:00:00",
  "driverName": "Rahim Uddin",
  "driverPhone": "+8801711000000",
  "status": "AVAILABLE"
}
```

#### Success Response (`201 Created`)
```json
{
  "id": 1,
  "vehicleNumber": "DHA-METRO-GA-12-3456",
  "vehicleType": "CAR",
  "brand": "Toyota",
  "model": "Corolla",
  "manufacturingYear": 2023,
  "color": "Silver",
  "fuelType": "HYBRID",
  "seatingCapacity": 5,
  "currentOdometer": 84500,
  "hasPhoto": true,
  "photoUpdatedAt": "2026-12-05T10:00:00",
  "driverId": null,
  "driverName": "Rahim Uddin",
  "driverPhone": "+8801711000000",
  "status": "AVAILABLE",
  "createdAt": "2026-11-12T09:00:00",
  "updatedAt": "2026-11-12T09:00:00"
}
```

---

### 2.5 Update Vehicle
* **Method:** `PUT`
* **Endpoint:** `/api/vehicles/{id}`
* **Headers:** `Content-Type: application/json`

#### Example Request Body
```json
{
  "vehicleNumber": "DHA-METRO-GA-12-3456",
  "vehicleType": "CAR",
  "brand": "Toyota",
  "model": "Corolla",
  "manufacturingYear": 2023,
  "color": "Black",
  "fuelType": "HYBRID",
  "seatingCapacity": 5,
  "currentOdometer": 84500,
  "hasPhoto": true,
  "photoUpdatedAt": "2026-12-05T10:00:00",
  "driverName": "Karim Ahmed",
  "driverPhone": "+8801811000000",
  "status": "IN_USE"
}
```

#### Success Response (`200 OK`)
```json
{
  "id": 1,
  "vehicleNumber": "DHA-METRO-GA-12-3456",
  "vehicleType": "CAR",
  "brand": "Toyota",
  "model": "Corolla",
  "manufacturingYear": 2023,
  "color": "Black",
  "fuelType": "HYBRID",
  "seatingCapacity": 5,
  "currentOdometer": 84500,
  "hasPhoto": true,
  "photoUpdatedAt": "2026-12-05T10:00:00",
  "driverId": null,
  "driverName": "Karim Ahmed",
  "driverPhone": "+8801811000000",
  "status": "IN_USE",
  "createdAt": "2026-11-12T09:00:00",
  "updatedAt": "2026-11-12T09:05:00"
}
```

---

> **Note.** `PUT /api/vehicles/{id}` never changes the assignment. While a driver
> is assigned, `driverName` and `driverPhone` in the body are ignored and the
> stored values keep mirroring the driver record. They behave as ordinary
> free-text fields only while no driver is assigned.
>
> A `status` in the body is applied through the same transition rules as section
> 2.19, so an update cannot move a vehicle to a state the dedicated endpoint
> would refuse. Omitting `status` keeps the stored value.

---

### 2.6 Delete Vehicle
* **Method:** `DELETE`
* **Endpoint:** `/api/vehicles/{id}`

#### Success Response (`204 No Content`)
Empty response body.

> **Note.** Deleting a vehicle deletes everything that belongs to it: its
> documents and their stored files (section 2.26), its maintenance history
> (section 2.32) and its assignment spells (section 2.15), and its photo
> (section 2.16). The drivers who held it are not touched.

---

### 2.7 Get Paginated Drivers
* **Method:** `GET`
* **Endpoint:** `/api/drivers?page=0&size=10`
* **Query Parameters:** the shared `page`, `size`, `search`, `sortBy`, `sortDir`,
  plus the filters below.

| Filter | Values |
| :--- | :--- |
| `status` | `ACTIVE`, `INACTIVE`, `ON_LEAVE`, `SUSPENDED` |
| `licenceExpiryStatus` | `NO_EXPIRY`, `VALID`, `EXPIRING_SOON`, `EXPIRED` |
| `assigned` | `true` for drivers who hold a vehicle, `false` for those who do not |

`licenceExpiryStatus` is derived from the licence date rather than stored, so it
is translated into the date comparison that produces it and the narrowing still
happens in the database. The boundaries are the ones in section 1.3, so a
filtered list always agrees with the status each driver in it reports.

`assigned` is the list behind the dashboard's `drivers.assigned` and
`drivers.unassigned` counts (section 2.34): `assigned=false` is how a client
finds the drivers who are free to take a vehicle. Omitting the parameter does not
narrow anything, which is not the same as `assigned=false`.

`search` looks through `fullName`, `phone`, `licenceNumber`, `nationalId` and
`email`.

`sortBy` accepts `id`, `fullName`, `phone`, `licenceNumber`, `licenceExpiryDate`,
`nationalId`, `dateOfBirth`, `email`, `joiningDate`, `status`, `createdAt`,
`updatedAt`.

Examples:

```
GET /api/drivers?search=rahim
GET /api/drivers?status=ACTIVE&sortBy=fullName&sortDir=asc
GET /api/drivers?licenceExpiryStatus=EXPIRED
GET /api/drivers?assigned=false&status=ACTIVE
GET /api/drivers?sortBy=licenceExpiryDate&sortDir=asc
```

Drivers are returned newest first (`id DESC`) by default, in the same
`PagedResponse` shape as vehicles.

#### Success Response (`200 OK`)
```json
{
  "content": [
    {
      "id": 1,
      "fullName": "Rahim Uddin",
      "phone": "+8801711000000",
      "licenceNumber": "DK-2019-0098765",
      "licenceExpiryDate": "2030-12-31",
      "licenceExpiryStatus": "VALID",
      "daysUntilLicenceExpiry": 1000,
      "nationalId": "1990123456789",
      "dateOfBirth": "1990-05-17",
      "email": "rahim.uddin@example.com",
      "address": "House 12, Road 5, Dhanmondi, Dhaka",
      "joiningDate": "2021-03-01",
      "hasPhoto": true,
      "photoUpdatedAt": "2026-12-05T10:00:00",
      "status": "ACTIVE",
      "createdAt": "2026-12-04T09:00:00",
      "updatedAt": "2026-12-04T09:00:00"
    }
  ],
  "hasNext": false,
  "totalElements": 1
}
```

---

### 2.8 Get Single Driver by ID
* **Method:** `GET`
* **Endpoint:** `/api/drivers/{id}`

Returns the driver object at the top level, or `404 Not Found` with
`"Driver not found with id: 99"` when no such driver exists.

---

### 2.9 Create Driver
* **Method:** `POST`
* **Endpoint:** `/api/drivers`

`fullName`, `phone` and `licenceNumber` are required; everything else is
optional. `phone` and `licenceNumber` are trimmed and must be unique
case-insensitively, so posting `dk-2019-0098765` when `DK-2019-0098765` exists
returns `409 Conflict`. Omitting `status` defaults it to `ACTIVE`.

#### Example Request Body
```json
{
  "fullName": "Rahim Uddin",
  "phone": "+8801711000000",
  "licenceNumber": "DK-2019-0098765",
  "licenceExpiryDate": "2030-12-31",
  "nationalId": "1990123456789",
  "dateOfBirth": "1990-05-17",
  "email": "rahim.uddin@example.com",
  "address": "House 12, Road 5, Dhanmondi, Dhaka",
  "joiningDate": "2021-03-01",
  "hasPhoto": true,
  "photoUpdatedAt": "2026-12-05T10:00:00",
  "status": "ACTIVE"
}
```

#### Success Response (`201 Created`)
The created driver, with `id`, `createdAt` and `updatedAt` filled in, and with
`licenceExpiryStatus` and `daysUntilLicenceExpiry` derived from
`licenceExpiryDate`.

---

### 2.10 Update Driver
* **Method:** `PUT`
* **Endpoint:** `/api/drivers/{id}`

A full replacement, like the vehicle update: every optional field absent from the
body is cleared. `status` is the one exception — when it is omitted the current
value is kept rather than nulled, because the column is non-nullable.

#### Success Response (`200 OK`)
The updated driver.

---

### 2.11 Delete Driver
* **Method:** `DELETE`
* **Endpoint:** `/api/drivers/{id}`

#### Success Response (`204 No Content`)
Empty response body.

> **Note.** A driver who currently holds a vehicle cannot be deleted; release
> them first (section 2.13). Deleting a released driver **keeps** their past
> spells in the assignment history (section 2.15) with the recorded name intact
> and `driverId` cleared, so the record of who drove what survives the driver
> record itself. Their photo goes with the record (section 2.17).

---

### 2.12 Assign a Driver to a Vehicle
* **Method:** `PUT`
* **Endpoint:** `/api/vehicles/{vehicleId}/driver/{driverId}`

The assignment is a sub-resource, so there is no request body. The same call both
assigns a driver to a vehicle that has none and replaces the one already there.

On success the vehicle's `driverName` and `driverPhone` are overwritten from the
driver record, so the flat fields and `driverId` can never disagree.

A driver whose licence has lapsed is refused here rather than merely flagged on a
screen: putting an unlicensed driver on the road is the one thing a fleet manager
must not be able to do by accident. A licence that is only `EXPIRING_SOON` is
still valid and is allowed through, and so is a driver with no recorded licence
date, since an absent date is unknown rather than lapsed.

The check is made when the assignment is created. A licence that lapses while the
driver is already holding a vehicle does not release the assignment on its own -
nothing runs in the background to do that - but the driver then appears under
`GET /api/drivers?licenceExpiryStatus=EXPIRED` and in the dashboard's
`drivers.licences.expired` count, which is how it comes to someone's attention.

Rules:

| Situation | Result |
| :--- | :--- |
| Vehicle does not exist | `404` — `"Vehicle not found with id: {id}"` |
| Driver does not exist | `404` — `"Driver not found with id: {id}"` |
| Driver is not `ACTIVE` | `400` — `"Driver 'X' is SUSPENDED and cannot be assigned to a vehicle"` |
| Driver's licence has expired | `400` — `"Driver 'X' has a licence that expired on 2026-03-01 and cannot be assigned to a vehicle"` |
| Driver already drives another vehicle | `409` — see section 3.5 |
| Driver already drives **this** vehicle | `200` — treated as a no-op |

#### Success Response (`200 OK`)
```json
{
  "id": 1,
  "vehicleNumber": "DHA-METRO-GA-12-3456",
  "vehicleType": "CAR",
  "brand": "Toyota",
  "model": "Corolla",
  "manufacturingYear": 2023,
  "color": "Silver",
  "fuelType": "HYBRID",
  "seatingCapacity": 5,
  "currentOdometer": 84500,
  "hasPhoto": true,
  "photoUpdatedAt": "2026-12-05T10:00:00",
  "driverId": 7,
  "driverName": "Rahim Uddin",
  "driverPhone": "+8801711000000",
  "status": "AVAILABLE",
  "createdAt": "2026-12-04T09:00:00",
  "updatedAt": "2026-12-04T09:10:00"
}
```

> **Note.** Assigning writes the assignment history (section 2.15): a new spell
> opens, and any spell the vehicle's previous driver still had open is closed at
> the same moment. Assigning the driver who already holds the vehicle changes
> nothing and does **not** split the running spell in two.

---

### 2.13 Remove a Vehicle's Driver
* **Method:** `DELETE`
* **Endpoint:** `/api/vehicles/{vehicleId}/driver`

Releases the driver. Unlike the other `DELETE` endpoints this returns the updated
vehicle rather than `204`, because the caller needs to see the cleared state.
`driverId`, `driverName` and `driverPhone` all become `null`; the driver record
itself is untouched and is free to be assigned elsewhere.

#### Success Response (`200 OK`)
The vehicle, with every driver field `null`.

> **Note.** Releasing closes the vehicle's running spell in the assignment
> history (section 2.15), which is what turns it into a readable record of
> dates rather than a list of current assignments.

---

### 2.14 A Driver's Vehicle
* **Method:** `GET`
* **Endpoint:** `/api/drivers/{driverId}/vehicle`

The assignment read from the driver's side. A driver holds at most one vehicle, so
this answers with that one vehicle rather than a list. Without it a client wanting
to show "currently driving" on a driver's page would have to fetch vehicles and
search them for the driver.

| Situation | Result |
| :--- | :--- |
| The driver holds a vehicle | `200` with the vehicle, exactly as section 2.2 returns it |
| The driver holds none | `204 No Content`, with no body |
| Driver does not exist | `404` — `"Driver not found with id: {id}"` |

`204` rather than `404` when nothing is assigned: the driver was found and the
answer is "none", which is an ordinary state rather than an error. A client can
tell the two apart from the status code alone, without reading an error body.

To go the other way - the drivers who are free to take a vehicle - use
`GET /api/drivers?assigned=false` (section 2.7).

#### Success Response (`200 OK`)
```json
{
  "id": 1,
  "vehicleNumber": "DHA-METRO-GA-12-3456",
  "vehicleType": "CAR",
  "brand": "Toyota",
  "model": "Corolla",
  "manufacturingYear": 2023,
  "color": "Silver",
  "fuelType": "HYBRID",
  "seatingCapacity": 5,
  "currentOdometer": 84500,
  "hasPhoto": true,
  "photoUpdatedAt": "2026-12-05T10:00:00",
  "driverId": 7,
  "driverName": "Rahim Uddin",
  "driverPhone": "+8801711000000",
  "status": "IN_USE",
  "createdAt": "2026-12-04T09:00:00",
  "updatedAt": "2026-12-04T09:10:00"
}
```

---

### 2.15 Assignment History
* **Method:** `GET`
* **Endpoint:** `/api/assignments`

Who held which vehicle, and when. One row per spell; the whole fleet in one
list, narrowed by the filters below. **Read-only** - `POST`, `PUT` and `DELETE`
on this path return `405 Method Not Allowed`. Spells are written by sections
2.12 and 2.13; see section 1.5 for the full table of what writes and closes
them.

#### Query Parameters
| Parameter | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `page` | `int` | `0` | Zero-based page index |
| `size` | `int` | `10` | Rows per page, capped at `100` |
| `sortBy` | `String` | `assignedAt` | One of `id`, `assignedAt`, `releasedAt`, `driverName`, `vehicleNumber` |
| `sortDir` | `String` | `desc` | `asc` or `desc` |
| `search` | `String` | - | Case-insensitive partial match on the recorded driver name or the vehicle number |
| `vehicleId` | `Long` | - | Only this vehicle's spells: its full history of hands |
| `driverId` | `Long` | - | Only this driver's spells. Finds nothing for a deleted driver - search their name instead |
| `active` | `Boolean` | - | `true`: the spells still running. `false`: the ones that have ended. Omitted: both |
| `from` | `LocalDate` | - | Only spells that **began** on or after this date |
| `to` | `LocalDate` | - | Only spells that **began** on or before this date, that whole day included |

The newest spell first by default, which is what a history is usually read for.
`from` and `to` bound the start of a spell, not its overlap with the range: a
spell that began in March and is still running is found by `from=2026-03-01`,
not by `from=2026-06-01`.

`search` matches the name recorded on the spell, not the driver table, so it
keeps finding the spells of a driver who has since been deleted.

#### Success Response (`200 OK`)
```json
{
  "content": [
    {
      "id": 12,
      "vehicleId": 1,
      "vehicleNumber": "DHA-METRO-GA-12-3456",
      "driverId": 7,
      "driverName": "Rahim Uddin",
      "assignedAt": "2026-12-01T09:00:00",
      "releasedAt": null,
      "active": true,
      "days": 4
    },
    {
      "id": 9,
      "vehicleId": 1,
      "vehicleNumber": "DHA-METRO-GA-12-3456",
      "driverId": null,
      "driverName": "Karim Mia",
      "assignedAt": "2026-09-15T08:30:00",
      "releasedAt": "2026-12-01T09:00:00",
      "active": false,
      "days": 77
    }
  ],
  "hasNext": false,
  "totalElements": 2
}
```

`days` counts whole days from the start to the release, or to now while the
spell is still open. `driverId: null` on the second row means that driver record
has been deleted; the name stays, so the history still reads.

#### Error Responses
| Condition | Response |
| :--- | :--- |
| `sortBy` not in the list above | `400` with the allowed fields named |
| `POST`, `PUT` or `DELETE` on this path | `405 Method Not Allowed` |
| Missing or invalid token | `401` |

---

### 2.16 A Vehicle's Photo
* **Endpoint:** `/api/vehicles/{vehicleId}/photo`

One path, three methods. Unlike the other sections this one covers all three,
because there is a single photo at a single address rather than a collection
with members: `PUT` puts a picture there, `GET` reads it, `DELETE` takes it
away. See section 1.6 for the limits and for what `photoUpdatedAt` is for.

#### `PUT` - upload or replace
* **Content-Type:** `multipart/form-data`

| Part | Required | Description |
| :--- | :--- | :--- |
| `file` | **Yes** | The image. `image/jpeg`, `image/png` or `image/webp`, up to 2 MB |

`PUT` rather than `POST`: there is nothing to add to, only one picture that is
either there or not, and sending the same file twice leaves the same state.
Uploading again replaces what was there - there is no second photo and no
history of previous ones.

##### Success Response (`200 OK`)
```json
{
  "id": 1,
  "contentType": "image/png",
  "sizeBytes": 148293,
  "photoUpdatedAt": "2026-12-05T10:00:00.123456"
}
```

Deliberately not the whole vehicle: the only thing that changed is the picture.
`photoUpdatedAt` is the value to append to the photo URL from now on.

##### Error Responses
| Condition | Response |
| :--- | :--- |
| No `file` part, or an empty file | `400` - `"A photo file is required"` |
| Not an allowed image type | `400` - the type sent and the allowed list |
| Larger than the limit | `400` - `"Photo is larger than the 2 MB limit"` |
| No such vehicle | `404` |
| `POST` or `PATCH` on this path | `405` |

A refused upload changes nothing: the vehicle keeps the photo it had, or none.

#### `GET` - read it
Returns the stored bytes under the type they were stored as, with
`Content-Disposition: inline` and `Cache-Control: no-cache, private`.

`inline`, not `attachment`: a photo is rendered in an image view, not
downloaded. `no-cache` lets a client keep a copy but makes it check first, so a
replaced photo is never shown in place of the new one even by a client that
ignores `photoUpdatedAt`.

| Condition | Response |
| :--- | :--- |
| The photo | `200` with the image bytes |
| The vehicle exists but has no photo | `404` - `"Vehicle 1 has no photo"` |
| No such vehicle | `404` - `"Vehicle not found with id: 9"` |

The two `404`s are worded apart on purpose: one means "upload one", the other
means the id is wrong.

> **Note.** Like every other endpoint this one needs the `Authorization` header
> (section 7), so the URL cannot be used as the `src` of a plain browser image
> tag - a tag sends no headers. A Flutter client passes the header the same way
> it does for every other request (`Image.network(url, headers: ...)`).

#### `DELETE` - remove it
| Condition | Response |
| :--- | :--- |
| Deleted | `204 No Content` |
| There was no photo | `404` |

The vehicle itself is untouched; only the picture goes.

---

### 2.17 A Driver's Photo
* **Endpoint:** `/api/drivers/{driverId}/photo`

Identical to section 2.16 in every respect - the same three methods, the same
parts, the same limits and the same responses, with `Driver` in place of
`Vehicle` in the messages. The validation is literally the same code, so the two
cannot come to accept different files.

---

### 2.18 Get a Vehicle's Status
* **Method:** `GET`
* **Endpoint:** `/api/vehicles/{vehicleId}/status`

Returns the current state together with the moves that are legal from it, so a
client can render a status control without hard-coding the rules.

#### Success Response (`200 OK`)
```json
{
  "vehicleId": 1,
  "vehicleNumber": "DHA-METRO-GA-12-3456",
  "status": "IN_USE",
  "allowedTransitions": ["AVAILABLE", "MAINTENANCE"],
  "driverAssigned": true
}
```

---

### 2.19 Change a Vehicle's Status
* **Method:** `PUT`
* **Endpoint:** `/api/vehicles/{vehicleId}/status/{status}`

No request body; the target state is the last path segment. Returns the updated
vehicle.

`IN_USE` is the guarded state. A vehicle only goes on the road from `AVAILABLE`,
and only comes off it to `AVAILABLE` or `MAINTENANCE`, so it can never be retired
or sent to a workshop while still recorded as being driven.

| From | May become |
| :--- | :--- |
| `AVAILABLE` | `IN_USE`, `MAINTENANCE`, `INACTIVE` |
| `IN_USE` | `AVAILABLE`, `MAINTENANCE` |
| `MAINTENANCE` | `AVAILABLE`, `INACTIVE` |
| `INACTIVE` | `AVAILABLE`, `MAINTENANCE` |

Setting the state a vehicle is already in is accepted as a no-op.

Rules:

| Situation | Result |
| :--- | :--- |
| Vehicle does not exist | `404` |
| Not a `VehicleStatus` value | `400` — lists the allowed values |
| Transition not in the table above | `400` — `"Vehicle status cannot change from IN_USE to INACTIVE. Allowed from IN_USE: AVAILABLE, MAINTENANCE"` |
| `IN_USE` with no assigned driver | `400` — `"A vehicle cannot be set to IN_USE without an assigned driver"` |

#### Success Response (`200 OK`)
The updated vehicle, in the usual vehicle shape.

---

### 2.20 List a Vehicle's Documents
* **Method:** `GET`
* **Endpoint:** `/api/vehicles/{vehicleId}/documents?page=0&size=10`

Ordered by soonest expiry first, with documents that never expire last, so the
papers needing attention lead the list. `404` if the vehicle does not exist.

* **Query Parameters:** `page`, `size`, and `archived`.

| `archived` | Returns |
| :--- | :--- |
| omitted, or `false` | The vehicle's **current** papers |
| `true` | The archive: papers a renewal replaced (section 2.23) |

Unlike every other filter in this API, omitting `archived` does narrow the list -
it is `false` by default rather than "do not narrow". That is deliberate: a paper
that was deliberately replaced should not keep appearing beside the live one. A
vehicle's screen shows the current papers, and its document history is one request
away with `archived=true`.

#### Success Response (`200 OK`)
```json
{
  "content": [
    {
      "id": 5,
      "vehicleId": 1,
      "vehicleNumber": "DHA-METRO-GA-12-3456",
      "documentType": "INSURANCE",
      "documentNumber": "INS-2026-0001",
      "issueDate": "2026-01-01",
      "expiryDate": "2027-01-01",
      "expiryStatus": "VALID",
      "daysUntilExpiry": 393,
      "fileName": "insurance.pdf",
      "contentType": "application/pdf",
      "fileSize": 24576,
      "notes": "Comprehensive cover",
      "archived": false,
      "supersededById": null,
      "uploadedAt": "2026-12-04T09:00:00",
      "updatedAt": "2026-12-04T09:00:00"
    }
  ],
  "hasNext": false,
  "totalElements": 1
}
```

With `archived=true` the same shape comes back with `archived` true and
`supersededById` naming the paper that replaced it.

---

### 2.21 Get a Single Document
* **Method:** `GET`
* **Endpoint:** `/api/vehicles/{vehicleId}/documents/{documentId}`

Returns the description only. Every document path is scoped by vehicle, so
asking for a document through a vehicle that does not own it is a `404` rather
than someone else's record.

---

### 2.22 Upload a Document
* **Method:** `POST`
* **Endpoint:** `/api/vehicles/{vehicleId}/documents`
* **Headers:** `Content-Type: multipart/form-data`

| Part | Required | Notes |
| :--- | :--- | :--- |
| `file` | **Yes** | The document itself |
| `documentType` | **Yes** | One of the `DocumentType` values |
| `documentNumber` | No | |
| `issueDate` | No | `YYYY-MM-DD` |
| `expiryDate` | No | `YYYY-MM-DD`, not before `issueDate` |
| `notes` | No | |

Accepted file types are `application/pdf`, `image/jpeg` and `image/png`, up to
**5 MB**. Both limits are configuration, not code: see `app.storage.*` in section
4. Any directory part of the sent file name is stripped before it is stored.

```bash
curl -X POST http://localhost:9001/api/vehicles/1/documents   -H "Authorization: Bearer $TOKEN"   -F "file=@insurance.pdf;type=application/pdf"   -F "documentType=INSURANCE"   -F "documentNumber=INS-2026-0001"   -F "issueDate=2026-01-01"   -F "expiryDate=2027-01-01"
```

| Situation | Result |
| :--- | :--- |
| Vehicle does not exist | `404` |
| `file` part missing | `400` — `"Required file part 'file' is missing"` |
| `documentType` missing | `400` — `"Required parameter 'documentType' is missing"` |
| Unknown `documentType` | `400` — lists the allowed values |
| File type not allowed | `400` — `"Unsupported file type 'text/plain'. Allowed values: application/pdf, image/jpeg, image/png"` |
| File over the limit | `400` — `"File is larger than the 5 MB limit"` |
| `expiryDate` before `issueDate` | `400` — `"Expiry date must not be before the issue date"` |

#### Success Response (`201 Created`)
The stored document's description.

---

### 2.23 Renew a Document
* **Method:** `POST`
* **Endpoint:** `/api/vehicles/{vehicleId}/documents/{documentId}/renew`
* **Headers:** `Content-Type: multipart/form-data`

Replaces a paper with its new copy in one request: the new file is stored and the
old document is marked as superseded by it. The old paper is **not** deleted - it
becomes archived, keeping the history - but it stops counting as a paper that
needs attention.

| Part | Required | Notes |
| :--- | :--- | :--- |
| `file` | **Yes** | The new document |
| `documentNumber` | No | The new policy or token number |
| `issueDate` | No | `YYYY-MM-DD` |
| `expiryDate` | No | `YYYY-MM-DD`, not before `issueDate` |
| `notes` | No | |

There is no `documentType` part. A renewal is the same kind of paper by
definition, so the type is taken from the document being replaced; sending one is
ignored rather than honoured, which is the point - it cannot be answered wrongly
and turn an insurance renewal into a registration.

The file limits are the ones in section 2.22, and they are checked before anything
is written, so a refused renewal leaves neither a new document nor an orphaned
file behind.

```bash
curl -X POST http://localhost:9001/api/vehicles/1/documents/4/renew   -H "Authorization: Bearer $TOKEN"   -F "file=@insurance-2027.pdf;type=application/pdf"   -F "documentNumber=INS-2027-0001"   -F "expiryDate=2028-01-01"
```

| Situation | Result |
| :--- | :--- |
| Vehicle or document does not exist | `404` |
| The document was already renewed | `409` - `"Document 4 was already renewed by document 5; renew that one instead"` |
| `file` part missing | `400` - `"Required file part 'file' is missing"` |
| File type or size not allowed | `400` - as in section 2.22 |
| `expiryDate` before `issueDate` | `400` - `"Expiry date must not be before the issue date"` |

Renewing an already renewed paper is refused rather than quietly allowed, because
it would fork the history: two papers each claiming to replace the same one. Renew
the current document instead, which chains cleanly - a paper may be renewed, and
its replacement renewed again, as often as the vehicle lives.

#### Success Response (`201 Created`)
The **new** document, with `archived` false and `supersededById` null. Fetching the
old one afterwards shows `archived` true and `supersededById` pointing at this new
id.

**Deleting a renewal.** If the new document is deleted (section 2.26), the paper it
replaced becomes current again. Without that, deleting a renewal would leave the
vehicle with an archived paper and no current one of that kind - worse than before
the renewal, and invisible in every list.

---

### 2.24 Download a Document's File
* **Method:** `GET`
* **Endpoint:** `/api/vehicles/{vehicleId}/documents/{documentId}/file`

Returns the bytes exactly as uploaded, under the stored `Content-Type`, with

```
Content-Disposition: attachment; filename="insurance.pdf"; filename*=UTF-8''insurance.pdf
```

`Content-Disposition` is in the CORS exposed-headers list, so a browser client
can read the file name on a cross-origin download.

---

### 2.25 Update a Document's Description
* **Method:** `PUT`
* **Endpoint:** `/api/vehicles/{vehicleId}/documents/{documentId}`
* **Headers:** `Content-Type: application/json`

Edits the description only; the stored file is never touched. To replace the
file, delete the document and upload it again.

```json
{
  "documentType": "INSURANCE",
  "documentNumber": "INS-2026-RENEWED",
  "issueDate": "2026-01-01",
  "expiryDate": "2028-01-01",
  "notes": "Renewed"
}
```

#### Success Response (`200 OK`)
The updated description, with `fileName`, `contentType` and `fileSize` unchanged.

---

### 2.26 Delete a Document
* **Method:** `DELETE`
* **Endpoint:** `/api/vehicles/{vehicleId}/documents/{documentId}`

Removes the description and the stored bytes together.

#### Success Response (`204 No Content`)
Empty response body.

> **Note.** Deleting a vehicle (section 2.6) deletes its documents and their files
> first, so no orphan is left behind and the delete is not refused by the foreign
> key.

---

### 2.27 List Documents Across the Fleet
* **Method:** `GET`
* **Endpoint:** `/api/documents?page=0&size=10`

Read-only, and the one place that answers "what is about to lapse" without
walking every vehicle. Creating, changing and deleting a document stay on the
vehicle that owns it (sections 2.22, 2.25, 2.26).

* **Query Parameters:** the shared `page`, `size`, `search`, `sortBy`, `sortDir`,
  plus the filters below.

| Filter | Values |
| :--- | :--- |
| `expiryStatus` | `NO_EXPIRY`, `VALID`, `EXPIRING_SOON`, `EXPIRED` |
| `documentType` | `REGISTRATION`, `TAX_TOKEN`, `INSURANCE`, `FITNESS_CERTIFICATE`, `ROUTE_PERMIT`, `OTHER` |
| `vehicleId` | A vehicle id, to narrow to one vehicle |
| `archived` | `false` (the default) for current papers, `true` for the archive |

`expiryStatus` is a derived value, not a column, so the filter is translated into
the date comparison that produces it and runs in the database: a page of expiring
documents stays one query no matter how large the fleet grows.

`archived` defaults to `false`, so this list answers "what is about to lapse"
about papers that are actually in force. It combines with the others, which is how
a renewal history is read: `archived=true&documentType=INSURANCE&vehicleId=1`. Note
that `expiryStatus=EXPIRED` alone returns nothing once every lapsed paper has been
renewed - which is the point of the figure.

`search` looks through the vehicle's number, `documentNumber`, `fileName` and
`notes`.

`sortBy` accepts `id`, `documentType`, `documentNumber`, `issueDate`,
`expiryDate`, `fileName`, `fileSize`, `vehicleNumber`, `uploadedAt`, `updatedAt`.
With no `sortBy` the default is not `id`: documents come soonest-expiry first,
with those that never expire last, which is the order a fleet manager wants.

Examples:

```
GET /api/documents?expiryStatus=EXPIRED
GET /api/documents?expiryStatus=EXPIRING_SOON&documentType=INSURANCE
GET /api/documents?vehicleId=7
GET /api/documents?search=DHA-METRO&sortBy=vehicleNumber&sortDir=asc
```

#### Success Response (`200 OK`)
```json
{
  "content": [
    {
      "id": 9,
      "vehicleId": 2,
      "vehicleNumber": "CTG-METRO-GA-33-3333",
      "documentType": "INSURANCE",
      "documentNumber": "INS-2025-0042",
      "issueDate": "2025-10-15",
      "expiryDate": "2026-10-15",
      "expiryStatus": "EXPIRED",
      "daysUntilExpiry": -50,
      "fileName": "insurance.pdf",
      "contentType": "application/pdf",
      "fileSize": 24576,
      "notes": null,
      "uploadedAt": "2026-12-04T09:00:00",
      "updatedAt": "2026-12-04T09:00:00"
    }
  ],
  "hasNext": false,
  "totalElements": 1
}
```

---

### 2.28 A Vehicle's Maintenance History
* **Method:** `GET`
* **Endpoint:** `/api/vehicles/{vehicleId}/maintenance?page=0&size=10`
* **Query Parameters:** `page`, `size`, `sortBy`, `sortDir`

Most recent service first by default, which is what a history is read for. `404`
if the vehicle does not exist.

#### Success Response (`200 OK`)
```json
{
  "content": [
    {
      "id": 3,
      "vehicleId": 1,
      "vehicleNumber": "DHA-METRO-GA-12-3456",
      "serviceDate": "2026-11-20",
      "maintenanceType": "OIL_CHANGE",
      "cost": 4500.00,
      "workshopName": "Navana Workshop, Tejgaon",
      "workshopContact": "+8801711222333",
      "odometerReading": 84500,
      "nextServiceDate": "2027-05-20",
      "notes": "Engine oil and filter replaced",
      "createdAt": "2026-12-04T09:00:00",
      "updatedAt": "2026-12-04T09:00:00"
    }
  ],
  "hasNext": false,
  "totalElements": 1
}
```

---

### 2.29 Get a Single Maintenance Record
* **Method:** `GET`
* **Endpoint:** `/api/vehicles/{vehicleId}/maintenance/{recordId}`

Scoped by vehicle, so asking for a record through a vehicle that does not own it
is a `404`.

---

### 2.30 Record Maintenance
* **Method:** `POST`
* **Endpoint:** `/api/vehicles/{vehicleId}/maintenance`
* **Headers:** `Content-Type: application/json`

`serviceDate` and `maintenanceType` are required; everything else is optional. A
future `serviceDate` is accepted, so planned work can be logged.

```json
{
  "serviceDate": "2026-11-20",
  "maintenanceType": "OIL_CHANGE",
  "cost": 4500.00,
  "workshopName": "Navana Workshop, Tejgaon",
  "workshopContact": "+8801711222333",
  "odometerReading": 84500,
  "nextServiceDate": "2027-05-20",
  "notes": "Engine oil and filter replaced"
}
```

| Situation | Result |
| :--- | :--- |
| Vehicle does not exist | `404` |
| `serviceDate` or `maintenanceType` missing | `400` with per-field errors |
| Unknown `maintenanceType` | `400` — lists the allowed values |
| `cost` or `odometerReading` negative | `400` — `"Cost must not be negative"` |
| `nextServiceDate` before `serviceDate` | `400` — `"Next service date must not be before the service date"` |

**`odometerReading` also updates the vehicle**, if it is higher than the reading
the vehicle already carries. A reading at or below it is still stored on the
service but leaves the vehicle alone, so typing in an old workshop slip cannot
rewind the vehicle's `currentOdometer`. See section 1.1.

#### Success Response (`201 Created`)
The stored record.

---

### 2.31 Update a Maintenance Record
* **Method:** `PUT`
* **Endpoint:** `/api/vehicles/{vehicleId}/maintenance/{recordId}`

A full replacement of the record's own fields; the vehicle it belongs to never
changes. The same validation as section 2.30 applies, and correcting
`odometerReading` upward moves the vehicle's `currentOdometer` with it - correcting
it downward does not pull the vehicle back.

---

### 2.32 Delete a Maintenance Record
* **Method:** `DELETE`
* **Endpoint:** `/api/vehicles/{vehicleId}/maintenance/{recordId}`

#### Success Response (`204 No Content`)
Empty response body.

Deleting a record does **not** lower the vehicle's `currentOdometer`. The distance
was covered whether or not the paperwork survives; correct the vehicle through
`PUT /api/vehicles/{id}` instead.

> **Note.** Deleting a vehicle (section 2.6) deletes its maintenance history and
> its documents first, so the foreign keys do not refuse the delete.

---

### 2.33 List Maintenance Across the Fleet
* **Method:** `GET`
* **Endpoint:** `/api/maintenance?page=0&size=10`

Read-only, for the questions that span the fleet: what one workshop has handled
this quarter, every brake job this year, what a vehicle has cost. Recording and
editing stay on the vehicle (sections 2.30 to 2.32).

* **Query Parameters:** the shared `page`, `size`, `search`, `sortBy`, `sortDir`,
  plus the filters below.

| Filter | Values |
| :--- | :--- |
| `maintenanceType` | One of the `MaintenanceType` values |
| `vehicleId` | A vehicle id, to narrow to one vehicle |
| `from` | `YYYY-MM-DD`; services on or after this date |
| `to` | `YYYY-MM-DD`; services on or before this date |

`from` and `to` are independent, so a half-open range is fine: `from` alone means
"everything since". `to` before `from` is a `400`.

`search` looks through the vehicle's number, `workshopName`, `workshopContact`
and `notes`.

`sortBy` accepts `id`, `serviceDate`, `maintenanceType`, `cost`, `workshopName`,
`odometerReading`, `nextServiceDate`, `vehicleNumber`, `createdAt`, `updatedAt`.
With no `sortBy` the default is newest service first.

Examples:

```
GET /api/maintenance?from=2026-01-01&to=2026-12-31
GET /api/maintenance?maintenanceType=ENGINE_REPAIR&sortBy=cost&sortDir=desc
GET /api/maintenance?search=navana
GET /api/maintenance?vehicleId=7
```

---

### 2.34 Dashboard Summary
* **Method:** `GET`
* **Endpoint:** `/api/dashboard/summary`

One request for the whole fleet's figures, so a dashboard does not have to call
every list endpoint and add things up itself. Every number is counted from the
real tables when the request arrives: nothing is cached, seeded or stored, so no
figure here can drift away from the rows it describes.

`asOf` is the date every section was computed against, read once per request so
the document, maintenance and expiry figures all describe the same day.

The figures here are counts; `GET /api/dashboard/alerts` (section 2.35) is the
same problems listed one by one. Both are built from the same queries and the
same windows, so a badge and the list behind it cannot disagree.

#### Success Response (`200 OK`)
```json
{
  "asOf": "2026-12-04",
  "vehicles": {
    "total": 4,
    "active": 2,
    "available": 1,
    "inUse": 1,
    "underMaintenance": 1,
    "inactive": 1,
    "withDriver": 2,
    "withoutDriver": 2
  },
  "drivers": {
    "total": 4,
    "active": 2,
    "onLeave": 1,
    "suspended": 1,
    "inactive": 0,
    "assigned": 2,
    "unassigned": 2,
    "licences": {
      "expired": 1,
      "expiringSoon": 1,
      "valid": 1,
      "noExpiry": 1,
      "warningDays": 30
    }
  },
  "documents": {
    "total": 4,
    "expired": 1,
    "expiringSoon": 1,
    "valid": 1,
    "noExpiry": 1,
    "archived": 2,
    "warningDays": 30
  },
  "maintenance": {
    "totalRecords": 3,
    "totalCost": 14500.00,
    "recordsLast30Days": 2,
    "costLast30Days": 4500.00,
    "lastServiceDate": "2026-12-03",
    "dueInNext30Days": 1
  }
}
```

**`vehicles`**

| Field | Meaning |
| :--- | :--- |
| `total` | Every vehicle |
| `active` | `available + inUse` — in service, on the road or waiting for its next trip |
| `available`, `inUse`, `underMaintenance`, `inactive` | One per `VehicleStatus`; these four add up to `total` |
| `withDriver`, `withoutDriver` | Whether a driver is assigned; these add up to `total` |

`underMaintenance` is the `MAINTENANCE` status, which is also what
`GET /api/vehicles?status=MAINTENANCE` returns.

**`drivers`**

| Field | Meaning |
| :--- | :--- |
| `total` | Every driver |
| `active`, `onLeave`, `suspended`, `inactive` | One per `DriverStatus`; these add up to `total` |
| `assigned`, `unassigned` | Whether a vehicle points at the driver; these add up to `total` |
| `licences` | The drivers counted by licence expiry, described below |

`assigned` is counted from the vehicles, not from a flag on the driver, so it
cannot disagree with `vehicles.withDriver`. Both figures are one request away from
the drivers behind them: `GET /api/drivers?assigned=false` lists the drivers free
to take a vehicle (section 2.7).

**`drivers.licences`**

| Field | Meaning |
| :--- | :--- |
| `expired`, `expiringSoon`, `valid`, `noExpiry` | One per `DocumentExpiryStatus`; these add up to `drivers.total` |
| `warningDays` | The window `expiringSoon` uses, the same one documents use |

Counted with the same boundaries a single driver's licence is judged against, so
each figure matches `GET /api/drivers?licenceExpiryStatus=...` exactly.
`expired` is the one to act on first: those drivers cannot be assigned to a
vehicle at all (section 2.12).

**`documents`**

| Field | Meaning |
| :--- | :--- |
| `total` | The **current** documents: those no renewal has replaced |
| `expired`, `expiringSoon`, `valid`, `noExpiry` | One per `DocumentExpiryStatus`; these add up to `total` |
| `archived` | Papers a renewal replaced (section 2.23). The whole table is `total + archived` |
| `warningDays` | The window `expiringSoon` uses, so a client can label it honestly |

Only current papers are counted. A renewed insurance did expire, but it is not a
problem any more, and counting it would mean `expired` could never fall however
promptly the paperwork was kept up; see section 1.3.

The four counts use the same boundaries a single document reports, so each one
matches `GET /api/documents?expiryStatus=...` exactly - which, like these counts,
is about current papers unless asked otherwise. `warningDays` is
configuration: set `DOCUMENT_EXPIRY_WARNING_DAYS` (section 4) and both this
figure and the counts move together.

**`maintenance`**

| Field | Meaning |
| :--- | :--- |
| `totalRecords` | Every maintenance record |
| `totalCost` | The sum of every `cost`; records with no cost count as zero |
| `recordsLast30Days` | Services dated in the last 30 days, today included |
| `costLast30Days` | What those services cost |
| `lastServiceDate` | The most recent `serviceDate`, or `null` with no records |
| `dueInNext30Days` | Vehicles whose **next** service falls between today and 30 days out |

Only the plan made at each vehicle's most recent service counts towards
`dueInNext30Days`, and overdue ones are not among them - the field says "next 30
days". The alerts feed reports the same plans, overdue ones included and marked
`CRITICAL`; see section 1.7 for why older plans are ignored.

An empty fleet returns zeros rather than nulls, except `lastServiceDate`, which
is `null` because there is no date to report.

---

### 2.35 Alerts Feed
* **Method:** `GET`
* **Endpoint:** `/api/dashboard/alerts`

Everything in the fleet that needs attention, in one list, worst first. The
summary says how many papers have lapsed; this says which ones. Section 1.7
describes what an alert is, what is left out and why.

Under `/api/dashboard` rather than beside the vehicles and drivers it talks
about, because it is the dashboard's list and it matches the dashboard's counts.
**Read-only:** `POST`, `PUT` and `DELETE` return `405`.

#### Query Parameters
| Parameter | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `page` | `int` | `0` | Zero-based page index |
| `size` | `int` | `10` | Rows per page, capped at `100` |
| `severity` | `Enum` | - | `CRITICAL` or `WARNING`. Omitted: both |
| `type` | `Enum` | - | One `AlertType`, for a screen that shows only paperwork or only services |

The two filters combine with `AND`, as everywhere else.

**There is no `sortBy`.** The order *is* the feed: `severity` first, then the
oldest `dueDate`, then a stable tie-break. Page one holds the fleet's most urgent
problems whatever source they came from, which is why the three queries are
merged and then sorted rather than sorted individually.

**There is no `vehicleId` filter.** Everything a client could ask about one
vehicle it already has from that vehicle's own documents and maintenance lists.
This feed answers the opposite question: what, across the whole fleet, needs
attention.

**A badge needs no second endpoint.** `?severity=CRITICAL&size=1` returns the
number in `totalElements` and one row, so the count behind a red dot is the same
count as the list it opens.

#### Success Response (`200 OK`)
```json
{
  "content": [
    {
      "type": "DOCUMENT_EXPIRED",
      "severity": "CRITICAL",
      "vehicleId": 1,
      "vehicleNumber": "DHA-METRO-GA-12-3456",
      "driverId": 7,
      "driverName": "Rahim Uddin",
      "referenceId": 5,
      "referenceType": "INSURANCE",
      "dueDate": "2026-11-01",
      "daysRemaining": -34
    },
    {
      "type": "MAINTENANCE_OVERDUE",
      "severity": "CRITICAL",
      "vehicleId": 2,
      "vehicleNumber": "DHA-METRO-KHA-11-2233",
      "driverId": null,
      "driverName": null,
      "referenceId": 11,
      "referenceType": "ROUTINE_SERVICE",
      "dueDate": "2026-11-28",
      "daysRemaining": -7
    },
    {
      "type": "LICENCE_EXPIRING",
      "severity": "WARNING",
      "vehicleId": 1,
      "vehicleNumber": "DHA-METRO-GA-12-3456",
      "driverId": 7,
      "driverName": "Rahim Uddin",
      "referenceId": null,
      "referenceType": null,
      "dueDate": "2026-12-20",
      "daysRemaining": 15
    }
  ],
  "hasNext": false,
  "totalElements": 3
}
```

The same `PagedResponse` shape as every other list, and `totalElements` counts
the alerts the filters matched rather than the whole feed.

#### Error Responses
| Condition | Response |
| :--- | :--- |
| `severity` or `type` not a member of its enum | `400` with the allowed values |
| `size` above `100`, or a negative `page` | `400` |
| `POST`, `PUT` or `DELETE` on this path | `405` |
| Missing or invalid token | `401` |

A page past the end is an empty `content` with the real `totalElements`, not an
error.

---

### 2.36 API Metadata
* **Method:** `GET`
* **Endpoint:** `/api/meta`

The reference data a client needs to build its own forms, so it does not have to
restate the API's values in its own code: every enum, the status moves a vehicle
may make, what each list can be sorted by, and the limits a request has to
respect.

All of it is read from the constants this application already validates requests
against - the enums themselves, `VehicleStatus.allowedTransitions()`, the sortable
fields each list rejects anything outside of, and the `app.storage` and
`app.documents` configuration - so it cannot describe an API different from the
one being served. Add a `MaintenanceType` on the server and every client's
dropdown gains it without being rebuilt.

Authentication is required, like every other endpoint; a client fetches this once
after logging in and keeps it for the session.

#### Success Response (`200 OK`)
```json
{
  "enums": {
    "vehicleType": ["CAR", "SUV", "VAN", "MICROBUS", "BUS", "TRUCK", "PICKUP", "MOTORCYCLE"],
    "fuelType": ["PETROL", "DIESEL", "OCTANE", "CNG", "LPG", "HYBRID", "ELECTRIC"],
    "vehicleStatus": ["AVAILABLE", "IN_USE", "MAINTENANCE", "INACTIVE"],
    "driverStatus": ["ACTIVE", "INACTIVE", "ON_LEAVE", "SUSPENDED"],
    "documentType": ["REGISTRATION", "TAX_TOKEN", "INSURANCE", "FITNESS_CERTIFICATE", "ROUTE_PERMIT", "OTHER"],
    "maintenanceType": ["ROUTINE_SERVICE", "OIL_CHANGE", "TYRE_CHANGE", "BRAKE_SERVICE", "ENGINE_REPAIR", "BODY_REPAIR", "ELECTRICAL", "AC_SERVICE", "INSPECTION", "ACCIDENT_REPAIR", "OTHER"],
    "expiryStatus": ["NO_EXPIRY", "VALID", "EXPIRING_SOON", "EXPIRED"],
    "alertType": ["DOCUMENT_EXPIRED", "DOCUMENT_EXPIRING", "LICENCE_EXPIRED", "LICENCE_EXPIRING", "MAINTENANCE_OVERDUE", "MAINTENANCE_DUE"],
    "alertSeverity": ["CRITICAL", "WARNING"]
  },
  "vehicleStatusTransitions": {
    "AVAILABLE": ["IN_USE", "MAINTENANCE", "INACTIVE"],
    "IN_USE": ["AVAILABLE", "MAINTENANCE"],
    "MAINTENANCE": ["AVAILABLE", "INACTIVE"],
    "INACTIVE": ["AVAILABLE", "MAINTENANCE"]
  },
  "lists": {
    "vehicles": { "sortableFields": ["brand", "createdAt", "..."], "defaultSortBy": "id", "defaultSortDir": "desc" },
    "drivers": { "sortableFields": ["createdAt", "dateOfBirth", "..."], "defaultSortBy": "id", "defaultSortDir": "desc" },
    "documents": { "sortableFields": ["documentNumber", "documentType", "..."], "defaultSortBy": "expiryDate", "defaultSortDir": "asc" },
    "maintenance": { "sortableFields": ["cost", "createdAt", "..."], "defaultSortBy": "serviceDate", "defaultSortDir": "desc" },
    "assignments": { "sortableFields": ["assignedAt", "driverName", "..."], "defaultSortBy": "assignedAt", "defaultSortDir": "desc" }
  },
  "limits": {
    "maxPageSize": 100,
    "defaultPageSize": 10,
    "maxDocumentSizeBytes": 5242880,
    "maxDocumentSize": "5 MB",
    "allowedDocumentContentTypes": ["application/pdf", "image/jpeg", "image/png"],
    "maxPhotoSizeBytes": 2097152,
    "maxPhotoSize": "2 MB",
    "allowedPhotoContentTypes": ["image/jpeg", "image/png", "image/webp"],
    "maxExportRows": 10000,
    "documentExpiryWarningDays": 30
  }
}
```

The `sortableFields` lists are abbreviated above; each is the full set from that
list's own section (2.1, 2.7, 2.15, 2.27, 2.33), sorted alphabetically - the same order
the error for a rejected `sortBy` lists them in.

**`vehicleStatusTransitions`** is the whole matrix, for deciding which controls a
screen offers in general. For one vehicle, `GET /api/vehicles/{id}/status`
(section 2.18) answers the same question about its current state and is the one to
use before offering a move.

**`limits`** is what a client checks against before sending, rather than after
being refused: `maxDocumentSizeBytes` and `allowedDocumentContentTypes` let an
upload form reject a file without a round trip, and `documentExpiryWarningDays`
lets a label read "expires within 30 days" with the real number in it. The photo
pair is reported separately because it is enforced separately: a photo form that
checked against the document limits would offer a file the server then refuses.
`maxExportRows` lets a screen warn that a download will be refused before the
user waits for it (section 2.37).

**No display labels.** Turning `AC_SERVICE` into words is presentation, and a
mechanical rendering would produce "Cng" and "Ac Service". The wording, and its
translation, belongs to the client.

---

### 2.37 CSV Exports
* **Method:** `GET`
* **Endpoints:**
  * `/api/export/vehicles`
  * `/api/export/drivers`
  * `/api/export/documents`
  * `/api/export/maintenance`
  * `/api/export/assignments`

Each list, as a CSV file. **Every endpoint takes the same filters and the same
`sortBy`/`sortDir` as the list it exports** - sections 2.1, 2.7, 2.27, 2.33 and
2.15 respectively - and the rows come from that list's own service, so the file
is what the screen was showing. A download that disagreed with the screen it was
taken from would be worse than no download: a spreadsheet gets forwarded and
acted on long after the screen is closed.

Under `/api/export` rather than `/api/vehicles/export`, which would have to be
told apart from `/api/vehicles/{id}` by route precedence, and because one place
for every export is easier to find than five.

#### What is different from a list
| | List | Export |
| :--- | :--- | :--- |
| `page`, `size` | Yes | **No.** An export is the whole filtered set |
| Response | `PagedResponse` JSON | `text/csv`, as an attachment |
| Too much data | Page through it | **Refused**, not truncated |

#### Query Parameters
Exactly the ones its list takes, minus `page` and `size`:

| Export | Parameters |
| :--- | :--- |
| `vehicles` | `search`, `status`, `vehicleType`, `fuelType`, `driverId`, `assigned`, `sortBy`, `sortDir` |
| `drivers` | `search`, `status`, `licenceExpiryStatus`, `assigned`, `sortBy`, `sortDir` |
| `documents` | `search`, `documentType`, `expiryStatus`, `vehicleId`, `archived`, `sortBy`, `sortDir` |
| `maintenance` | `search`, `maintenanceType`, `vehicleId`, `from`, `to`, `sortBy`, `sortDir` |
| `assignments` | `search`, `vehicleId`, `driverId`, `active`, `from`, `to`, `sortBy`, `sortDir` |

An unknown `sortBy` or a filter value outside its enum is the same `400` the list
gives, with the same message: the export did not re-implement the rule, it called
the list that enforces it.

#### Success Response (`200 OK`)
```
Content-Type: text/csv;charset=UTF-8
Content-Disposition: attachment; filename="vehicles-2026-12-05.csv"
```
```csv
id,vehicleNumber,vehicleType,brand,model,manufacturingYear,color,...
1,DHA-METRO-GA-12-3456,CAR,Toyota,Corolla,2023,"Silver, metallic",...
2,DHA-METRO-KHA-11-2233,VAN,Nissan,Urvan,,,...
```

The columns are the fields of that list's response, in the same order, **derived
ones included**: a driver export carries `licenceExpiryStatus` and
`daysUntilLicenceExpiry`, a document export `expiryStatus` and `daysUntilExpiry`.
Those are what the screen shows, so they are what the file has to show.

| Detail | Why |
| :--- | :--- |
| The file begins with a UTF-8 byte order mark | Excel on Windows otherwise reads a UTF-8 file as the system code page and turns every Bengali name into rubbish. Three bytes, ignored by everything else |
| Rows end `CRLF` | What RFC 4180 specifies and what Excel and LibreOffice expect |
| A field containing a comma, a quote or a newline is quoted, and inner quotes doubled | RFC 4180 escaping. One comma in an address would otherwise shift every later column of that row - and the file would still open, silently wrong |
| An absent value is an empty cell | Not the four letters `null`. An empty cell reads as "not recorded", which is what null means |
| A cost is written plain | `12000.00`, never `1.2E+4` |
| The file name carries the date | A folder of downloads all called `vehicles.csv` tells nobody which is which |
| An empty list still returns a file | The header row alone, so the columns are visible and a client's parser has something to read |
| `attachment`, unlike a photo | A CSV is saved and opened in a spreadsheet, never rendered in the page |

**The export is a snapshot.** It is read in one repeatable-read transaction, so
paging through a list that someone else is editing cannot skip a row or write one
twice.

#### Error Responses
| Condition | Response |
| :--- | :--- |
| More rows than `app.export.max-rows` (10,000 by default) | `400` - `"This export would contain 42000 rows, which is more than the limit of 10000. Narrow it with the filters and try again"` |
| Unknown `sortBy`, or a filter value outside its enum | `400`, as on the list |
| `POST`, `PUT` or `DELETE` | `405` |
| Missing or invalid token | `401` |

The row limit is **refused, never silently applied**. A CSV that is missing rows
but looks complete is the one failure here nobody would catch: it opens, it looks
right, and it is wrong. The count is known from the first page's `totalElements`,
so the refusal happens before a byte is written. `GET /api/meta` reports the limit
as `limits.maxExportRows` so a client can warn before asking.

---

## 3. Error Responses

### 3.1 Duplicate Resource (`409 Conflict`)
Returned when creating or updating a resource whose natural key already exists:
a vehicle's `vehicleNumber`, or a driver's `phone` or `licenceNumber`.
```json
{
  "timestamp": "2026-11-12T09:00:00",
  "status": 409,
  "error": "Conflict",
  "message": "Vehicle with number 'DHA-METRO-GA-12-3456' already exists"
}
```

### 3.2 Validation Error (`400 Bad Request`)
Returned when required fields are missing/blank or an invalid enum/payload is sent.
```json
{
  "timestamp": "2026-11-12T09:00:00",
  "status": 400,
  "error": "Bad Request",
  "message": "Vehicle number is required; Vehicle type is required; Brand is required; Model is required",
  "errors": {
    "vehicleNumber": "Vehicle number is required",
    "vehicleType": "Vehicle type is required",
    "brand": "Brand is required",
    "model": "Model is required"
  }
}
```



### 3.3 Invalid Enum Value (`400 Bad Request`)
Raised for an unknown enum in a request body and, in the same shape, for one in a
path variable such as `PUT /api/vehicles/1/status/SOLD`.
Returned when an enum field carries a value outside its allowed set. The offending
field appears in `errors`, and the message lists the accepted values.
```json
{
  "timestamp": "2026-11-21T20:29:25.3569484",
  "status": 400,
  "error": "Bad Request",
  "message": "Invalid value 'Car' for vehicleType. Allowed values: CAR, SUV, VAN, MICROBUS, BUS, TRUCK, PICKUP, MOTORCYCLE",
  "errors": {
    "vehicleType": "Invalid value 'Car' for vehicleType. Allowed values: CAR, SUV, VAN, MICROBUS, BUS, TRUCK, PICKUP, MOTORCYCLE"
  }
}
```

Malformed JSON and unparseable path or query parameters still return the generic
`"Invalid request payload or parameters"` message with no `errors` map.

### 3.4 Unauthenticated (`401 Unauthorized`)
Returned when the `Authorization` header is missing, malformed, expired or signed
with the wrong key.
```json
{
  "timestamp": "2026-11-21T20:55:38.868196100",
  "status": 401,
  "error": "Unauthorized",
  "message": "Authentication required. Send a valid Bearer token."
}
```

A failed login returns the same status with a different message:
```json
{
  "timestamp": "2026-11-21T20:53:09.3869992",
  "status": 401,
  "error": "Unauthorized",
  "message": "Invalid username or password"
}
```
The message is identical for an unknown username and a wrong password, so the
response cannot be used to discover which usernames exist.

---

### 3.5 Resource In Use (`409 Conflict`)
Returned when an operation would break an existing link between two records: a
driver who already drives another vehicle, or deleting a driver who is still
assigned. Release the assignment with `DELETE /api/vehicles/{vehicleId}/driver`
first.
```json
{
  "timestamp": "2026-12-04T09:00:00",
  "status": 409,
  "error": "Conflict",
  "message": "Driver 'Rahim Uddin' is already assigned to vehicle 'DHA-METRO-GA-12-3456'"
}
```

---

### 3.6 Invalid List Parameter (`400 Bad Request`)
Returned for a query parameter a list endpoint cannot honour. The message always
names what was allowed, so a client can correct the request without guessing.
```json
{
  "timestamp": "2026-12-04T09:00:00",
  "status": 400,
  "error": "Bad Request",
  "message": "Cannot sort by 'password'. Allowed values: brand, createdAt, currentOdometer, driverName, fuelType, id, manufacturingYear, model, seatingCapacity, status, updatedAt, vehicleNumber, vehicleType"
}
```

Sorting always places rows with no value **last**, in both directions. Without
that, PostgreSQL puts nulls first on a descending sort and `sortBy=cost&sortDir=desc`
would lead with a record whose cost is unknown rather than with the most expensive
one.

Other messages in the same shape: `"Invalid value 'sideways' for sortDir. Allowed
values: asc, desc"`, `"Page size must not be greater than 100"`, `"Page size must
not be less than one"`, `"Page index must not be less than zero"`. An unknown
enum in a filter is reported as section 3.3.

---

## 4. Configuration Profiles

All vehicle data is real, database-backed data — the application ships with no
seed or mock records. The database starts empty and is populated through the
`POST /api/vehicles` endpoint.

The database is **PostgreSQL**. Configuration is split across three files in
`src/main/resources`:

| File | Purpose |
| :--- | :--- |
| `application.properties` | Shared settings; binds to `${PORT:9001}` and activates `dev` by default |
| `application-dev.properties` | Local PostgreSQL datasource, `ddl-auto=update`, SQL logging on |
| `application-prod.properties` | Env-supplied credentials, `ddl-auto=validate`, SQL logging off, tuned pool |

| Setting | `dev` | `prod` |
| :--- | :--- | :--- |
| `spring.jpa.hibernate.ddl-auto` | `update` | `validate` |
| Datasource | hardcoded localhost | `${DB_URL}` / `${DB_USER}` / `${DB_PASSWORD}` |
| `spring.jpa.show-sql` | `true` | `false` |

Activate production with `SPRING_PROFILES_ACTIVE=prod`.

Uploaded documents are stored in the database, so their size is capped in
`application.properties`:

| Property | Default | Purpose |
| :--- | :--- | :--- |
| `app.storage.max-file-size` | `5MB` (`MAX_DOCUMENT_SIZE`) | Largest document the application accepts |
| `app.storage.allowed-content-types` | `application/pdf,image/jpeg,image/png` | Everything else is refused before a byte is stored |
| `spring.servlet.multipart.max-file-size` | `10MB` | The servlet limit, kept above the application one on purpose |
| `spring.servlet.multipart.max-request-size` | `12MB` | |
| `app.photos.max-file-size` | `2MB` (`MAX_PHOTO_SIZE`) | Largest vehicle or driver photo the application accepts |
| `app.photos.allowed-content-types` | `image/jpeg,image/png,image/webp` | Images only; separate from the document types so a PDF cannot be uploaded as a photo |
| `app.export.max-rows` | `10000` (`EXPORT_MAX_ROWS`) | Most rows one CSV export may contain. An export above it is refused, never truncated |
| `app.export.page-size` | `100` | How many rows are read at a time while a file is written. Clamped to the page size the lists accept |
| `app.documents.expiry-warning-days` | `30` (`DOCUMENT_EXPIRY_WARNING_DAYS`) | How far ahead a document counts as `EXPIRING_SOON` |

Changing the warning window changes both the reported `expiryStatus` and what the
`expiryStatus` filter returns, together, because the filter is derived from the
same rule. Nothing has to be recalculated or migrated: no expiry state is stored.

The servlet limit is the higher of the two so that an oversized file is rejected
by the application check, which answers with the documented `400` envelope, rather
than by the container, whose error is blunter. A file that exceeds even the
servlet limit still returns a `400` in the same shape.

---

## 5. Database Setup

### 5.1 Local development

The `dev` profile expects PostgreSQL on `localhost:5432`. Credentials are read
from the `DB_USER` and `DB_PASSWORD` environment variables so that no real
password is ever committed.

Create a dedicated role and database once, as the `postgres` superuser. The role
owns the database, so it needs no further grants:

```powershell
$psql = "C:\Program Files\PostgreSQL\18\bin\psql.exe"
& $psql -U postgres -h 127.0.0.1 -c "CREATE USER stark_vms WITH PASSWORD 'choose-a-password';"
& $psql -U postgres -h 127.0.0.1 -c "CREATE DATABASE advance_stark_vms OWNER stark_vms;"
```

Then store the credentials in the environment (new terminals pick these up; an
already-running editor must be restarted):

```powershell
setx DB_USER "stark_vms"
setx DB_PASSWORD "choose-a-password"
```

Run `./gradlew bootRun`. With `ddl-auto=update`, Hibernate creates every
table on first start, and the API is available at `http://localhost:9001/api`.

If table creation fails with `permission denied for schema public`, grant it
explicitly: `GRANT ALL ON SCHEMA public TO stark_vms;`

### 5.2 Case-insensitive uniqueness

`vehicleNumber` is compared case-insensitively by the service layer, so
`POST`ing `abc-123` when `ABC-123` exists returns `409 Conflict`. PostgreSQL
comparisons are case-sensitive by default, so the plain `UNIQUE` constraint
Hibernate generates does not enforce that rule at the database level. Add a
functional unique index once per database to enforce it there as well:

```sql
CREATE UNIQUE INDEX IF NOT EXISTS ux_vehicles_vehicle_number_lower
  ON vehicles (LOWER(vehicle_number));
```

The same rule applies to every natural key added since. A driver's `phone` and
`licence_number` are both compared case-insensitively by `DriverService`, so each
needs its own functional index:

```sql
CREATE UNIQUE INDEX IF NOT EXISTS ux_drivers_phone_lower
  ON drivers (LOWER(phone));
CREATE UNIQUE INDEX IF NOT EXISTS ux_drivers_licence_number_lower
  ON drivers (LOWER(licence_number));
```

A `username` is the same case-insensitively too - `AuthService` looks one up
without regard to case, so two spellings of one name would not be two accounts
but a lookup that fails for both:

```sql
CREATE UNIQUE INDEX IF NOT EXISTS ux_users_username_lower
  ON users (LOWER(username));
```

Hibernate's `validate` does not inspect indexes, so these indexes are safe to add
by hand and will not cause schema validation to fail.

### 5.3 Production schema

The `prod` profile uses `ddl-auto=validate`: Hibernate never alters the schema, it
only verifies that the schema matches the entities. Apply the schema below to the
production database once, before the first deploy.

This DDL was exported from a schema Hibernate generated itself, so the column
types match exactly what `validate` expects. It already includes the
case-insensitive index from section 5.2.

```sql
CREATE TABLE vehicles (
    id                 bigint                          NOT NULL,
    vehicle_number     character varying(255)          NOT NULL,
    vehicle_type       character varying(255)          NOT NULL,
    brand              character varying(255)          NOT NULL,
    model              character varying(255)          NOT NULL,
    manufacturing_year integer,
    color              character varying(255),
    fuel_type          character varying(255),
    seating_capacity   integer,
    current_odometer   integer,
    photo_updated_at   timestamp(6) without time zone,
    driver_id          bigint,
    driver_name        character varying(255),
    driver_phone       character varying(255),
    status             character varying(255)          NOT NULL,
    created_at         timestamp(6) without time zone  NOT NULL,
    updated_at         timestamp(6) without time zone  NOT NULL,
    CONSTRAINT vehicles_vehicle_type_check CHECK (vehicle_type::text = ANY (ARRAY['CAR','SUV','VAN','MICROBUS','BUS','TRUCK','PICKUP','MOTORCYCLE']::text[])),
    CONSTRAINT vehicles_fuel_type_check    CHECK (fuel_type::text    = ANY (ARRAY['PETROL','DIESEL','OCTANE','CNG','LPG','HYBRID','ELECTRIC']::text[])),
    CONSTRAINT vehicles_status_check       CHECK (status::text       = ANY (ARRAY['AVAILABLE','IN_USE','MAINTENANCE','INACTIVE']::text[]))
);

ALTER TABLE vehicles ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME vehicles_id_seq START WITH 1 INCREMENT BY 1 CACHE 1
);

ALTER TABLE vehicles ADD CONSTRAINT vehicles_pkey PRIMARY KEY (id);
ALTER TABLE vehicles ADD CONSTRAINT uk_vehicles_vehicle_number UNIQUE (vehicle_number);

CREATE UNIQUE INDEX ux_vehicles_vehicle_number_lower
    ON vehicles (LOWER(vehicle_number));
```

`vehicles.driver_id` references `drivers.id`, so the `drivers` table below must be
created before this foreign key is added:

```sql
ALTER TABLE vehicles ADD CONSTRAINT fk_vehicles_driver
    FOREIGN KEY (driver_id) REFERENCES drivers (id);
```

The `users` table holds login accounts. Passwords are stored only as BCrypt
hashes, never in plain text.

```sql
CREATE TABLE users (
    id         bigint                          NOT NULL,
    username   character varying(255)          NOT NULL,
    password   character varying(255)          NOT NULL,
    full_name  character varying(255)          NOT NULL,
    created_at timestamp(6) without time zone  NOT NULL
);

ALTER TABLE users ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME users_id_seq START WITH 1 INCREMENT BY 1 CACHE 1
);

ALTER TABLE users ADD CONSTRAINT users_pkey PRIMARY KEY (id);
ALTER TABLE users ADD CONSTRAINT uk_users_username UNIQUE (username);

CREATE UNIQUE INDEX ux_users_username_lower
    ON users (LOWER(username));
```

The `drivers` table holds the people who drive the fleet. `phone` and
`licence_number` are natural keys and are both compared case-insensitively by the
service layer, so each carries a functional unique index as described in section 5.2.

```sql
CREATE TABLE drivers (
    id                  bigint                          NOT NULL,
    full_name           character varying(255)          NOT NULL,
    phone               character varying(255)          NOT NULL,
    licence_number      character varying(255)          NOT NULL,
    licence_expiry_date date,
    national_id         character varying(255),
    date_of_birth       date,
    email               character varying(255),
    address             character varying(255),
    joining_date        date,
    photo_updated_at    timestamp(6) without time zone,
    status              character varying(255)          NOT NULL,
    created_at          timestamp(6) without time zone  NOT NULL,
    updated_at          timestamp(6) without time zone  NOT NULL,
    CONSTRAINT drivers_status_check CHECK (status::text = ANY (ARRAY['ACTIVE','INACTIVE','ON_LEAVE','SUSPENDED']::text[]))
);

ALTER TABLE drivers ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME drivers_id_seq START WITH 1 INCREMENT BY 1 CACHE 1
);

ALTER TABLE drivers ADD CONSTRAINT drivers_pkey PRIMARY KEY (id);
ALTER TABLE drivers ADD CONSTRAINT uk_drivers_phone UNIQUE (phone);
ALTER TABLE drivers ADD CONSTRAINT uk_drivers_licence_number UNIQUE (licence_number);

CREATE UNIQUE INDEX ux_drivers_phone_lower
    ON drivers (LOWER(phone));
CREATE UNIQUE INDEX ux_drivers_licence_number_lower
    ON drivers (LOWER(licence_number));
```

Vehicle documents are split in two. `vehicle_documents` holds the description and
is the table every listing reads; `vehicle_document_files` holds the bytes under
the same id, so a listing never loads a single file.

`superseded_by_id` points at the document that replaced this one, and is a
foreign key back into the same table. A row with it set is archived; a row with it
null is a current paper. Because the table references itself, deleting documents
means clearing that column on the rows that point at the ones going, which the
service does before it deletes anything.

```sql
CREATE TABLE vehicle_documents (
    id              bigint                          NOT NULL,
    vehicle_id      bigint                          NOT NULL,
    document_type   character varying(255)          NOT NULL,
    document_number character varying(255),
    issue_date      date,
    expiry_date     date,
    file_name       character varying(255)          NOT NULL,
    content_type    character varying(255)          NOT NULL,
    file_size       bigint                          NOT NULL,
    notes            character varying(255),
    superseded_by_id bigint,
    uploaded_at     timestamp(6) without time zone  NOT NULL,
    updated_at      timestamp(6) without time zone  NOT NULL,
    CONSTRAINT vehicle_documents_document_type_check CHECK (document_type::text = ANY (ARRAY['REGISTRATION','TAX_TOKEN','INSURANCE','FITNESS_CERTIFICATE','ROUTE_PERMIT','OTHER']::text[]))
);

ALTER TABLE vehicle_documents ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME vehicle_documents_id_seq START WITH 1 INCREMENT BY 1 CACHE 1
);

ALTER TABLE vehicle_documents ADD CONSTRAINT vehicle_documents_pkey PRIMARY KEY (id);
ALTER TABLE vehicle_documents ADD CONSTRAINT fk_vehicle_documents_vehicle
    FOREIGN KEY (vehicle_id) REFERENCES vehicles (id);
ALTER TABLE vehicle_documents ADD CONSTRAINT fk_vehicle_documents_superseded_by
    FOREIGN KEY (superseded_by_id) REFERENCES vehicle_documents (id);

CREATE TABLE vehicle_document_files (
    id      bigint NOT NULL,
    content bytea  NOT NULL
);

ALTER TABLE vehicle_document_files ADD CONSTRAINT vehicle_document_files_pkey PRIMARY KEY (id);
ALTER TABLE vehicle_document_files ADD CONSTRAINT fk_vehicle_document_files_document
    FOREIGN KEY (id) REFERENCES vehicle_documents (id);
```

```sql
CREATE TABLE vehicle_photos (
    id           bigint                 NOT NULL,
    content_type character varying(255) NOT NULL,
    content      bytea                  NOT NULL
);

ALTER TABLE vehicle_photos ADD CONSTRAINT vehicle_photos_pkey PRIMARY KEY (id);
ALTER TABLE vehicle_photos ADD CONSTRAINT fk_vehicle_photos_vehicle
    FOREIGN KEY (id) REFERENCES vehicles (id);

CREATE TABLE driver_photos (
    id           bigint                 NOT NULL,
    content_type character varying(255) NOT NULL,
    content      bytea                  NOT NULL
);

ALTER TABLE driver_photos ADD CONSTRAINT driver_photos_pkey PRIMARY KEY (id);
ALTER TABLE driver_photos ADD CONSTRAINT fk_driver_photos_driver
    FOREIGN KEY (id) REFERENCES drivers (id);
```

The photo tables have no identity column: the primary key **is** the owner's id,
which is what limits a vehicle or a driver to one photo without a unique
constraint to enforce it. `vehicles.photo_updated_at` and
`drivers.photo_updated_at` are the only photo columns on the owners; both are
nullable, and null means there is no photo.

```sql
CREATE TABLE driver_assignments (
    id          bigint                          NOT NULL,
    vehicle_id  bigint                          NOT NULL,
    driver_id   bigint,
    driver_name character varying(255)          NOT NULL,
    assigned_at timestamp(6) without time zone  NOT NULL,
    released_at timestamp(6) without time zone
);

ALTER TABLE driver_assignments ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME driver_assignments_id_seq START WITH 1 INCREMENT BY 1 CACHE 1
);

ALTER TABLE driver_assignments ADD CONSTRAINT driver_assignments_pkey PRIMARY KEY (id);
ALTER TABLE driver_assignments ADD CONSTRAINT fk_driver_assignments_vehicle
    FOREIGN KEY (vehicle_id) REFERENCES vehicles (id);
ALTER TABLE driver_assignments ADD CONSTRAINT fk_driver_assignments_driver
    FOREIGN KEY (driver_id) REFERENCES drivers (id);
```

`driver_id` is nullable and `driver_name` is not: deleting a driver clears the
reference and keeps the spell readable. `released_at` null marks the current
assignment, so there is at most one such row per vehicle.

`content` is `bytea`, not `oid`, and the entity is deliberately **not** annotated
`@Lob`. On PostgreSQL `@Lob` on a byte array maps to an `oid` large object held
outside the table: deleting the row leaves the object behind in `pg_largeobject`
until someone runs `vacuumlo`, which is a storage leak with no visible symptom.
This was caught during testing - two large objects survived deleting every
document - so if this entity is ever changed, check the generated column is still
`bytea`.

`maintenance_records` is the fleet's service history.

```sql
CREATE TABLE maintenance_records (
    id                bigint                          NOT NULL,
    vehicle_id        bigint                          NOT NULL,
    service_date      date                            NOT NULL,
    maintenance_type  character varying(255)          NOT NULL,
    cost              numeric(12,2),
    workshop_name     character varying(255),
    workshop_contact  character varying(255),
    odometer_reading  integer,
    next_service_date date,
    notes             character varying(1000),
    created_at        timestamp(6) without time zone  NOT NULL,
    updated_at        timestamp(6) without time zone  NOT NULL,
    CONSTRAINT maintenance_records_maintenance_type_check CHECK (maintenance_type::text = ANY (ARRAY['ROUTINE_SERVICE','OIL_CHANGE','TYRE_CHANGE','BRAKE_SERVICE','ENGINE_REPAIR','BODY_REPAIR','ELECTRICAL','AC_SERVICE','INSPECTION','ACCIDENT_REPAIR','OTHER']::text[]))
);

ALTER TABLE maintenance_records ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME maintenance_records_id_seq START WITH 1 INCREMENT BY 1 CACHE 1
);

ALTER TABLE maintenance_records ADD CONSTRAINT maintenance_records_pkey PRIMARY KEY (id);
ALTER TABLE maintenance_records ADD CONSTRAINT fk_maintenance_records_vehicle
    FOREIGN KEY (vehicle_id) REFERENCES vehicles (id);
```

To regenerate it after an entity change, let Hibernate build the table locally with
the `dev` profile and dump the structure again:

```powershell
& "C:\Program Files\PostgreSQL\18\bin\pg_dump.exe" -U stark_vms --schema-only `
    --no-owner --no-privileges -t vehicles advance_stark_vms
```

---

## 6. Deployment (Render)

Render has no native Java runtime, so the backend is deployed as a Docker
container. The repository holds the backend and the Flutter frontend side by
side, so the service's **root directory is `backend`** — that is the Dockerfile's
build context and what its own paths are relative to.

Everything the service needs is described in `render.yaml` at the repository
root, so the deployment is not a form to fill in by hand.

### 6.1 The database is hosted separately

`render.yaml` describes the service and not the database, which is a decision
rather than an omission. Render allows one free PostgreSQL per workspace and
deletes it thirty days after it is created — so on the free plan it is both the
piece most likely to be unavailable when the blueprint runs, and the piece most
likely to take the data with it a month later.

The database is therefore any managed PostgreSQL that publishes a
`postgres://user:password@host/database` connection string, named to the
service in `DATABASE_URL`. Nothing in the application knows which host it is.
Neon's free plan is a good fit — it does not expire, and it keeps the
connection string in the one form this application already understands. Put it
in the region nearest the service: every query crosses that distance.

Whatever the host puts after the `?` travels through untouched, so
`?sslmode=require`, which managed hosts generally insist on, needs no handling.

### 6.2 Deploying from the blueprint

1. Create the database with the host of your choice and apply the schema once
   — section 6.4. The `prod` profile runs with `ddl-auto=validate` and refuses
   to start against an empty database.
2. Render dashboard → **New** → **Blueprint**, pick this repository.
3. Render reads `render.yaml`, creates the service, and asks for the four
   values it is not allowed to invent: `DATABASE_URL`, `ADMIN_USERNAME`,
   `ADMIN_PASSWORD` and `CORS_ALLOWED_ORIGINS`.
4. Deploy. On first start the administrator account is created from
   `ADMIN_USERNAME` / `ADMIN_PASSWORD`; it is created only if that username does
   not already exist, so a later restart never overwrites a changed password.
5. Log in once against `https://<service>.onrender.com/api/auth/login` to
   confirm, then set `CORS_ALLOWED_ORIGINS` to the deployed frontend's origin.

To create the service through the dashboard instead, the form needs the same
four things `render.yaml` carries, and each is a way to get it wrong: runtime
**Docker**, root directory **`backend`**, health check path
**`/actuator/health`**, and `SPRING_PROFILES_ACTIVE=prod`.

### 6.3 Environment variables

| Variable | Value |
| :--- | :--- |
| `SPRING_PROFILES_ACTIVE` | `prod` — without it the `dev` profile runs, looking for PostgreSQL on the container's own localhost |
| `DATABASE_URL` | the hosted database's own connection string, pasted in at deploy time |
| `JWT_SECRET` | HS256 signing key, at least 32 characters; generated by Render |
| `ADMIN_USERNAME` | bootstrap administrator, created on first start |
| `ADMIN_PASSWORD` | that account's password, stored only as a BCrypt hash |
| `CORS_ALLOWED_ORIGINS` | the deployed frontend's origin |

`PORT` is injected by Render automatically and must not be set manually.

**`DATABASE_URL`.** A managed host publishes its connection string as
`postgres://user:password@host/database`, which is not a JDBC URL.
`RenderDatabaseUrl`, an `EnvironmentPostProcessor` registered in
`META-INF/spring.factories`, converts it into `spring.datasource.url`,
`.username` and `.password` before the context is built. So the host's string
is used as the host wrote it, instead of being split by hand into three
variables that go stale the first time the password is rotated. A password
containing characters that must be escaped in a URL is handled: the credentials
are URL-decoded. Parameters after the `?` are kept, so `sslmode` and the like
reach the driver; a few that only `libpq` understands, such as
`channel_binding`, are ignored by the JDBC driver rather than refused. An explicitly set `DB_URL` always wins — a deployment that
spells out its own JDBC URL is making a deliberate choice — and a malformed
`DATABASE_URL` fails startup with a sentence naming the mistake, rather than
being ignored and surfacing later as a connection refused to localhost.

`DB_URL` / `DB_USER` / `DB_PASSWORD` remain the way to point the application at
a database that publishes no single connection string, which is how local
development is set up (section 5.1).

**`CORS_ALLOWED_ORIGINS`** takes a comma-separated list and defaults to `*`,
which is fine while nothing is deployed and too open once it is. It is matched as
a pattern, so a wildcard covers a hosting platform's preview subdomains:

```
https://stark-vms.netlify.app,https://*--stark-vms.netlify.app
```

A request from any other origin is rejected at the pre-flight.

**`JWT_SECRET`** must be a fixed value: the token is stateless, so a restart does
not log anyone out — provided the secret survives it. Under `prod` a missing or
short secret is a startup failure; the `dev` profile generates a random one and
warns, which means tokens stop working across a restart.

### 6.4 Applying the schema

`backend/schema.sql` holds the production schema from section 5.3 as one file
that runs: every table, index and constraint, in an order that works, wrapped in
a transaction so a partial schema is never left behind.

Take the database's connection string from its host and run it once, before
the first deploy:

```
psql "<connection string>" -v ON_ERROR_STOP=1 -f backend/schema.sql
```

`ON_ERROR_STOP=1` matters: without it psql reports an error and carries on, and
the first sign of a half-applied schema is the service failing to start.

With `ddl-auto=validate` the application never changes the schema, so a later
migration is applied the same way — by hand, deliberately.

### 6.5 Health check

The health check path must be `/actuator/health`. It is the only actuator
endpoint exposed and, with `/api/auth/login`, the only path reachable without a
token; it answers `200` with `{"status":"UP"}`.

This matters: every other path requires authentication, so a health check left on
the default `/` reads the `401` as an unhealthy instance and restarts the service
in a loop.

### 6.6 What the free tier costs

- **The service sleeps after 15 minutes idle** and takes the better part of a
  minute to answer the request that wakes it. The frontend's connect timeout is
  90 seconds for exactly this reason; a shorter one would fail against a server
  that was about to answer perfectly well.
- **A free database is usually asleep too.** Most free plans suspend an idle
  database and take a moment to wake it, which lands on top of the service's
  own cold start rather than instead of it.
- The container is held to 512 MB, so the image starts the JVM with
  `-XX:MaxRAMPercentage=60.0 -XX:+UseSerialGC`. The percentage governs only the
  heap while the limit governs everything, and Spring Boot's non-heap footprint
  is 100–150 MB.

The connection pool is sized for this: five connections, a thirty-second
connection timeout, and connections recycled before a remote host drops them
for inactivity.

---

## 7. Authentication

Vehicle endpoints are protected with a stateless JWT bearer token. There is no
sign-up endpoint: accounts are created by the server operator, and the first
administrator is bootstrapped from environment variables on startup.

### 7.1 Log in
* **Method:** `POST`
* **Endpoint:** `/api/auth/login`
* **Headers:** `Content-Type: application/json`
* **Auth:** none — this is the only open endpoint

#### Request
```json
{ "username": "admin", "password": "your-password" }
```

#### Success Response (`200 OK`)
```json
{
  "token": "eyJhbGciOiJIUzI1NiJ9...",
  "tokenType": "Bearer",
  "expiresIn": 86400,
  "user": { "id": 1, "username": "admin", "fullName": "Administrator" }
}
```

`expiresIn` is in seconds. Blank fields return `400` with an `errors` map, and
wrong credentials return `401` (see section 3.4).

### 7.2 Open an account
* **Method:** `POST`
* **Endpoint:** `/api/auth/register`
* **Headers:** `Content-Type: application/json`
* **Auth:** none — opening an account cannot require one

#### Request
```json
{ "username": "rahim", "password": "a-good-password", "fullName": "Rahim Uddin" }
```

| Field | Rule |
| :--- | :--- |
| `username` | 3–50 characters; letters, digits, dots, underscores and hyphens only |
| `password` | 8–72 characters |
| `fullName` | 1–100 characters |

The password's upper bound is not arbitrary. BCrypt hashes at most 72 bytes and
discards the rest without complaint, so a longer one is **refused rather than
truncated** — accepting it would leave the account weaker than the person who
typed it believes.

#### Success Response (`201 Created`)

The same body as a login, because the account it just created is signed in. A
person who has typed a password should not be asked to type it again to reach
the screen they were already heading for.

```json
{
  "token": "eyJhbGciOiJIUzI1NiJ9...",
  "tokenType": "Bearer",
  "expiresIn": 86400,
  "user": { "id": 7, "username": "rahim", "fullName": "Rahim Uddin" }
}
```

#### Refusals

A taken username is `409` (section 3.1):

```json
{ "status": 409, "message": "Username 'rahim' is already taken" }
```

**A username is the same name whatever its case.** `Rahim` and `rahim` are one
account, not two: login looks a username up without regard to case, so allowing
both would not create a second account — it would break the lookup for both of
them. A unique index on the lowered username enforces this in the database, so
two requests racing for one name end with one refused rather than with a pair
of rows nobody can sign in to.

Anything that breaks a rule above is `400` with an `errors` map naming every
field at once (section 3.2), so a form shows all its problems in one round trip.

#### There are no roles

Every account this creates can do everything: read the fleet, change it, and
delete from it. There is no administrator, no read-only account and no
ownership — whoever signs in holds the whole system. Leaving this endpoint open
to the internet therefore means the fleet is open to the internet. A deployment
that needs otherwise should put registration behind a shared code, or behind an
existing session, before it is exposed.

### 7.3 Current user
* **Method:** `GET`
* **Endpoint:** `/api/auth/me`
* **Auth:** required

Returns the account the token belongs to. Use it to validate a stored token on
app start.

```json
{ "id": 1, "username": "admin", "fullName": "Administrator" }
```

### 7.4 Calling protected endpoints

Send the token on every `/api/vehicles` request:

```
Authorization: Bearer eyJhbGciOiJIUzI1NiJ9...
```

The token is signed with HS256 and carries `sub` (username), `uid`, `name`,
`iat` and `exp`. It is stateless, so a server restart does not log users out —
provided `JWT_SECRET` is set to a fixed value.

### 7.5 Required environment variables

| Variable | Required | Purpose |
| :--- | :--- | :--- |
| `JWT_SECRET` | **yes in prod** | HS256 signing key, minimum 32 characters |
| `JWT_EXPIRY_SECONDS` | no | Token lifetime, default `86400` (24 hours) |
| `ADMIN_USERNAME` | first run | Username of the bootstrap administrator |
| `ADMIN_PASSWORD` | first run | Password for that account, hashed before storage |
| `ADMIN_FULL_NAME` | no | Display name, default `Administrator` |

The admin account is created only when `ADMIN_USERNAME` does not already exist,
so restarting never overwrites a changed password. If `JWT_SECRET` is missing the
`prod` profile fails to start; the `dev` profile generates a random secret and
logs a warning, which means tokens issued before a restart stop working.

Set them locally the same way as the database credentials:

```powershell
setx JWT_SECRET "a-long-random-string-of-at-least-32-characters"
setx ADMIN_USERNAME "admin"
setx ADMIN_PASSWORD "choose-a-password"
```

No password or secret belongs in a committed file. CORS is configured in
`SecurityConfig`, not with `@CrossOrigin`: once Spring Security is on the
classpath the filter chain rejects the pre-flight `OPTIONS` request before it
reaches a controller, so annotation-based CORS silently stops working.
