


---- ============================================================
---- 2021
---- ============================================================

CREATE TABLE thesis.NBAC_2021_recombined AS
SELECT
    "YEAR",
    "NFIREID",
    ST_UnaryUnion(ST_Collect("geom")) AS geom,
    "FIRECAUS",
    SUM("POLY_HA") AS POLY_HA,
    SUM("ADJ_HA") AS ADJ_HA,
    CASE
        WHEN "HS_SDATE" IS NULL THEN "AG_SDATE"
        WHEN "AG_SDATE" IS NULL THEN "HS_SDATE"
        ELSE LEAST("HS_SDATE", "AG_SDATE")
    END AS s_date_early
FROM thesis."NBAC_2021_epsg3978"
GROUP BY
    "YEAR","NFIREID","FIRECAUS",
    "HS_SDATE","AG_SDATE";

---- ============================================================
---- 2022
---- ============================================================
CREATE TABLE thesis.NBAC_2022_recombined AS
SELECT
    "YEAR",
    "NFIREID",
    ST_UnaryUnion(ST_Collect("geom")) AS geom,
    "FIRECAUS",
    SUM("POLY_HA") AS POLY_HA,
    SUM("ADJ_HA") AS ADJ_HA,
    CASE
        WHEN "HS_SDATE" IS NULL THEN "AG_SDATE"
        WHEN "AG_SDATE" IS NULL THEN "HS_SDATE"
        ELSE LEAST("HS_SDATE", "AG_SDATE")
    END AS s_date_early
FROM thesis."NBAC_2022_epsg3978"
GROUP BY
    "YEAR","NFIREID","FIRECAUS",
    "HS_SDATE","AG_SDATE";


---- ============================================================
---- 2023
---- ============================================================
CREATE TABLE thesis.NBAC_2023_recombined AS
SELECT
    "YEAR",
    "NFIREID",
    ST_UnaryUnion(ST_Collect("geom")) AS geom,
    "FIRECAUS",
    SUM("POLY_HA") AS POLY_HA,
    SUM("ADJ_HA") AS ADJ_HA,
    CASE
        WHEN "HS_SDATE" IS NULL THEN "AG_SDATE"
        WHEN "AG_SDATE" IS NULL THEN "HS_SDATE"
        ELSE LEAST("HS_SDATE", "AG_SDATE")
    END AS s_date_early
FROM thesis."NBAC_2023_epsg3978_2"
GROUP BY
    "YEAR","NFIREID","FIRECAUS",
    "HS_SDATE","AG_SDATE";


---- ============================================================
---- 2024
---- ============================================================
CREATE TABLE thesis.NBAC_2024_recombined AS
SELECT
    "YEAR",
    "NFIREID",
    ST_UnaryUnion(ST_Collect("geom")) AS geom,
    "FIRECAUS",
    SUM("POLY_HA") AS POLY_HA,
    SUM("ADJ_HA") AS ADJ_HA,
    CASE
        WHEN "HS_SDATE" IS NULL THEN "AG_SDATE"
        WHEN "AG_SDATE" IS NULL THEN "HS_SDATE"
        ELSE LEAST("HS_SDATE", "AG_SDATE")
    END AS s_date_early
FROM thesis."NBAC_2024_epsg3978_2"
GROUP BY
    "YEAR","NFIREID","FIRECAUS",
    "HS_SDATE","AG_SDATE";

---- ============================================================
---- union recombined tables
---- ============================================================
CREATE TABLE thesis.NBAC_union AS
SELECT * FROM thesis.NBAC_2021_recombined
UNION ALL
SELECT * FROM thesis.NBAC_2022_recombined
UNION ALL
SELECT * FROM thesis.NBAC_2023_recombined
UNION ALL
SELECT * FROM thesis.NBAC_2024_recombined;

---- ============================================================
---- add index
---- ============================================================
ALTER TABLE thesis.NBAC_union
ADD COLUMN fid BIGINT;

UPDATE thesis.NBAC_union
SET fid = sub.rn
FROM (
    SELECT
        ctid,
        ROW_NUMBER() OVER (ORDER BY "YEAR","NFIREID") AS rn
    FROM thesis.NBAC_union
) sub
WHERE thesis.NBAC_union.ctid = sub.ctid;


-- set spatial index
CREATE INDEX NBAC_union_gix
ON thesis.NBAC_union
USING GIST (geom);


-- =============================
-- Intersect point ignitions and perimeters on geometry + date
-- ============================================================

CREATE TABLE thesis.intersects_r_date AS
select
    point.*
FROM thesis."NFDB_point_20250519" AS point
INNER JOIN thesis.NBAC_union AS poly
    ON ST_Intersects(
           point.geom,
           poly.geom
       )
   AND point."REP_DATE" = poly.s_date_early;


-- ============================================================
-- Spatial index  intersects
-- ============================================================

CREATE INDEX intersects_r_date_gix
ON thesis.intersects_r_date
USING GIST (geom);


-- ============================================================
-- Spatial index for 2024 intersects
-- ============================================================



CREATE TABLE thesis.lightning_2022_3978_canada AS
select l.*
from thesis.lightning_2022_3978 l
join thesis.outline_provinces_3978 o
on st_intersects(l.geom,o.geom)

CREATE INDEX lightning_2022_3978_canada_gix
ON thesis.lightning_2022_3978_canada
USING GIST (geom);

-- ============================================================
-- Union on lightning data
-- ============================================================
CREATE TABLE thesis.total_lightning AS
select "id", "geom", "time" from thesis.lightning_2022_3978_canada
union all 
select "fid" as id, "geom", "time" from thesis.lightning_2023_3978
union all 
select "fid" as id, "geom", "time" from thesis.lightning_2024 


-- ============================================================
-- Spatial index for lightning
-- ============================================================

CREATE INDEX total_lightning_gix
ON thesis.total_lightning
USING GIST (geom);




-- ============================================================
-- Filter fire points (2024)
--   - remove lightning-related ignitions
--   - remove road-proximate ignitions
-- ============================================================


CREATE TABLE thesis.filtered_firepoints_total_5_2000_1000 AS

WITH fire_near_lightning AS (
    SELECT fire.id
    FROM thesis.intersects_r_date AS fire
    INNER JOIN thesis."total_lightning" AS light
       ON ST_DWithin(fire.geom, light.geom, 2000)
       AND fire."REP_DATE" BETWEEN
           light.date_part
           AND light.date_part + INTERVAL '5 days'

    -- NOTE:
    -- Using ST_Buffer(light.geom, 2000) assumes CRS units are meters.

),

fire_near_road AS (
    SELECT fire.id
    FROM thesis.intersects_r_date AS fire
    JOIN thesis.joined_roadnetwork_3978 AS road
        ON ST_DWithin(fire.geom,road.geom,1000)
               
    -- NOTE:
    -- Buffering fire points per row may be expensive.
)

SELECT
    fire.*
FROM thesis.intersects_r_date AS fire
WHERE NOT EXISTS (
    SELECT 1 FROM fire_near_lightning l WHERE l.id = fire.id
)
AND NOT EXISTS (
    SELECT 1 FROM fire_near_road r WHERE r.id = fire.id
);


-- ============================================================
-- Spatial index for filtered fire points
-- ============================================================

CREATE INDEX filtered_firepoints_total_5_2000_1000_geom_gist
ON thesis.filtered_firepoints_total_7_4000_2000
USING GIST (geom);


-- ============================================================
-- Perimeter selection: 2024 perimeters linked to 2023 fires
-- ============================================================


-- filtered 2023 perimeters with a 2024 ignition match

CREATE TABLE thesis.filtered_perimeters_total AS
SELECT DISTINCT
    nbac.*
    	, fire."YEAR" as reignition_year

FROM thesis.NBAC_union AS nbac
JOIN thesis.filtered_firepoints_total_5_2000_1000 AS fire
    ON ST_Dwithin(fire.geom,nbac.geom, 1000)
and EXTRACT(YEAR FROM nbac.s_date_early) = fire."YEAR" - 1;


CREATE INDEX filtered_perimeters_total_gix
ON thesis.filtered_perimeters_total
USING GIST (geom);


-- filtered 2024 ignotion intersecting with a 2023 perimeter

CREATE TABLE thesis.reigniting_firepoints_prev_year_perimeters AS
SELECT DISTINCT
    fire.*
    , EXTRACT(YEAR FROM nbac.s_date_early) as perimeter_year
FROM thesis.filtered_firepoints_total_5_2000_1000 AS fire
JOIN thesis.filtered_perimeters_total AS nbac
ON ST_Dwithin(fire.geom,nbac.geom, 1000)
and EXTRACT(YEAR FROM nbac.s_date_early) = fire."YEAR" - 1;



CREATE INDEX reigniting_firepoints_prev_year_perimeters_gix
ON thesis.reigniting_firepoints_prev_year_perimeters
USING GIST (geom);


-- 2024 perimeters based on new ignitions




CREATE TABLE thesis."new_perimeters_from_reignitions" AS
SELECT DISTINCT
    perimeter.*
FROM thesis.NBAC_union AS perimeter
JOIN thesis.reigniting_firepoints_prev_year_perimeters AS fire
ON ST_Dwithin(perimeter.geom,fire.geom, 2000)
and EXTRACT(YEAR FROM perimeter.s_date_early) = fire."YEAR"
where EXTRACT(MONTH FROM perimeter.s_date_early) in (1,2,3,4,5,6,7)
--and perimeter."FIRECAUS" != 'Human';



-- ============================================================
-- Spatial index for selected 2024 perimeters
-- ============================================================

CREATE INDEX new_perimeters_from_reignitions_geom_gist
ON thesis.new_perimeters_from_reignitions
USING GIST (geom);


---- ============================================================
---- Table with calculation data including the area of the 2023 perimeter, the filled area of the 2023 perimeter, the distance from the 2024 ignition point 
---- to the closest OUTER BORDER of the 2023 perimeter and the distance from the 2024 ignition point 
-- to the closest EDGE of the 2023 perimeter (allowing for lakes in the shape).
---- ============================================================
CREATE TABLE calculation_table_combined_total_5ld_2000lb_1000rb_1000p as

WITH p2023_dumped AS (
    SELECT
        p.fid,
        p.geom,
        p.s_date_early,
        d.geom AS dumped_geom
    FROM thesis.NBAC_union p
    CROSS JOIN LATERAL ST_Dump(p.geom) AS d
),


p2023_metrics AS (
    SELECT
        fid,
        geom,
        s_date_early,

        ST_Area(geom) AS original_area_2023,

        ST_UnaryUnion(
            ST_Collect(
                ST_MakePolygon(
                    ST_ExteriorRing(dumped_geom)
                )
            )
        ) AS filled_geom_2023,

        ST_Area(
            ST_UnaryUnion(
                ST_Collect(
                    ST_MakePolygon(
                        ST_ExteriorRing(dumped_geom)
                    )
                )
            )
        ) AS filled_area_2023

    FROM p2023_dumped
    GROUP BY fid, geom, s_date_early
),

fire_to_2023_distances AS (
    SELECT
        fire.id AS fire_id,
        fire.geom AS fire_geom,
        p.fid AS p2023_fid,
        p.original_area_2023,
        p.filled_area_2023,

        /* -----------------------------------------
           Signed distance to ANY perimeter
           ----------------------------------------- */
        CASE
            WHEN ST_Covers(p.geom, fire.geom)
                THEN -ST_Distance(fire.geom, ST_Boundary(p.geom))
            ELSE
                ST_Distance(fire.geom, ST_Boundary(p.geom))
        END AS signed_dist_to_2023_perimeter,

        /* -----------------------------------------
           Signed distance to OUTER edge only
           ----------------------------------------- */
        CASE
            WHEN ST_Covers(p.filled_geom_2023, fire.geom)
                THEN 
                    - ST_Distance(
					    fire.geom,
					    ST_Boundary(p.filled_geom_2023)
					)
            ELSE

            		ST_Distance(
							    fire.geom,
							    ST_Boundary(p.filled_geom_2023)
						)
        END AS signed_dist_to_2023_outer_edge

    FROM thesis.filtered_firepoints_total_7_4000_2000 fire
    JOIN p2023_metrics p
      ON ST_Dwithin(fire.geom,p.geom, 1000)
and EXTRACT(YEAR FROM p.s_date_early) = fire."YEAR" - 1
    JOIN p2023_dumped d
      ON d.fid = p.fid

    GROUP BY
        fire.id,
        fire.geom,
        p.fid,
        p.geom,
        p.filled_geom_2023,
        p.original_area_2023,
        p.filled_area_2023
)

SELECT
    p_2024.fid,
    p_2024.geom,
    p_2024.s_date_early,
    p_2024.adj_ha,
    p_2024.poly_ha,
    ST_Area(p_2024.geom) AS area_new_year,
	match.fire_id as fire_id_point,
    match.signed_dist_to_2023_perimeter as dist_to_closest_perimeter,
    match.signed_dist_to_2023_outer_edge as dist_to_closest_outer_edge,
    match.original_area_2023 as original_area_prev_year,
    match.filled_area_2023 as filled_area_prev_year

FROM thesis.new_perimeters_from_reignitions p_2024 --thesis."NBAC_2024_epsg3978" gewisseld
JOIN fire_to_2023_distances match
  ON ST_Intersects(
       p_2024.geom,
       ST_Buffer(match.fire_geom, 1000)
     );

