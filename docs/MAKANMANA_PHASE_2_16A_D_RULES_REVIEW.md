# Phase 2.16A-D — fitness_profiles Rules Review

## Rule (deployed)
```
function fitNum(d,k,lo,hi){ return !(k in d) || (d[k] is number && d[k]>=lo && d[k]<=hi); }
function fitProfileInBounds(d){ return fitNum(d,'heightCm',100,250) && fitNum(d,'weightKg',25,400)
  && fitNum(d,'age',10,120) && fitNum(d,'trainingDaysPerWeek',1,7)
  && fitNum(d,'sessionDurationMinutes',5,240) && fitNum(d,'stepTarget',0,100000); }
function fitTouchesBounded(d){ return 'heightCm' in d || 'weightKg' in d || 'age' in d
  || 'trainingDaysPerWeek' in d || 'sessionDurationMinutes' in d || 'stepTarget' in d; }
match /fitness_profiles/{uid} {
  allow read: if isOwner(uid);
  allow write: if isOwner(uid) && (!fitTouchesBounded(request.resource.data)
                                   || fitProfileInBounds(request.resource.data));
}
```

## Verified (emulator 7/7 PASS, byte-identical to deployed)
- own valid profile write: **allowed**
- cross-UID write: **denied**
- height=0 / negative-or-extreme weight / age out-of-range: **rejected**
- trainingDays 0 and 8 / sessionDuration below/above / stepTarget negative/above: **rejected**
- valid full profile incl training fields: **allowed**
- Sport Mood-only partial merge: **allowed** (no bounded field present)
- delete: unchanged (governed by broader user rules); read: unchanged

## Bypass note
`fitNum` validates each bounded field **only when present** — a valid single-field update is not
blocked by absent others, and a partial merge cannot smuggle an out-of-range bounded field (it is
checked when present). Non-numeric/malformed values fail `is number`.
