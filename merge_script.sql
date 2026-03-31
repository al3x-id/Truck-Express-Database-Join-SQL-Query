/*
Truck Express Logistics DATABASE SCHEMA
=========================

1. DRIVERS
   - Primary Key: driver_id
   - Contains: Driver demographics, employment history, license info
   
2. TRUCKS
   - Primary Key: truck_id
   - Contains: Fleet equipment details, acquisition info, status
   
3. TRAILERS
   - Primary Key: trailer_id
   - Contains: Trailer inventory, types, status
   
4. CUSTOMERS
   - Primary Key: customer_id
   - Contains: Customer accounts, contract types, revenue potential
   
5. FACILITIES
   - Primary Key: facility_id
   - Contains: Terminal and warehouse locations, capacity
   
6. ROUTES
   - Primary Key: route_id
   - Contains: Origin-destination pairs, distances, rate structures
   
7. LOADS
   - Primary Key: load_id
   - Foreign Keys: customer_id, route_id
   - Contains: Shipment details, revenue, booking type
   
8. TRIPS
   - Primary Key: trip_id
   - Foreign Keys: load_id, driver_id, truck_id, trailer_id
   - Contains: Actual trip performance, fuel consumption, duration
   
9. FUEL_PURCHASES
   - Primary Key: fuel_purchase_id
   - Foreign Keys: trip_id, truck_id, driver_id
   - Contains: Fuel transactions, prices, locations
   
10. MAINTENANCE_RECORDS
    - Primary Key: maintenance_id
    - Foreign Keys: truck_id
    - Contains: Service history, costs, downtime
    
11. DELIVERY_EVENTS
    - Primary Key: event_id
    - Foreign Keys: load_id, trip_id, facility_id
    - Contains: Pickup/delivery timestamps, detention, on-time status
    
12. SAFETY_INCIDENTS
    - Primary Key: incident_id
    - Foreign Keys: trip_id, truck_id, driver_id
    - Contains: Accidents, violations, damage costs
    
13. DRIVER_MONTHLY_METRICS (Aggregated)
    - Composite Key: driver_id, month
    - Contains: Monthly performance summaries per driver
    
14. TRUCK_UTILIZATION_METRICS (Aggregated)
    - Composite Key: truck_id, month
    - Contains: Monthly equipment utilization summaries

KEY RELATIONSHIPS:
- loads -> customers (many-to-one)
- loads -> routes (many-to-one)
- trips -> loads (one-to-one)
- trips -> drivers (many-to-one)
- trips -> trucks (many-to-one)
- trips -> trailers (many-to-one)
- fuel_purchases -> trips (many-to-one)
- maintenance_records -> trucks (many-to-one)
- delivery_events -> trips (many-to-one)
- safety_incidents -> trips (many-to-one)

Merge tables into:
1. Executive Overview
2. Route & Customer Profitability
3. Fleet & Asset Utilization :- Truck performance, Revenue per truck, Trailer utilization
4. Driver Performance & Safety
5. Fuel Maintenance Cost Control :- Fuel cost, Maintenance
6. Safety Metrics & Compliance
7. Seasonal Patterns & Demand Trends
for further Analysis 
*/

-- Executive Overview -Merge: loads, fuel_purchases, maintenance_records
# =============================================================================
CREATE VIEW executive_overview AS
SELECT
	l.load_id,
    l.load_date,
    DATE_FORMAT(l.load_date, '%Y-%m') AS month_year,
    l.revenue,
    l.booking_type,
    f.monthly_fuel_cost,
    m.monthly_maintenance_cost
FROM loads l
LEFT JOIN (
	SELECT
		DATE_FORMAT(purchase_date, '%Y-%m') AS month_year,
        ROUND(SUM(total_cost), 2) AS monthly_fuel_cost
	FROM fuel_purchases
    GROUP BY month_year
) f ON DATE_FORMAT(l.load_date, '%Y-%m') = f.month_year
LEFT JOIN (
	SELECT
		DATE_FORMAT(maintenance_date, '%Y-%m') AS month_year,
        ROUND(SUM(total_cost), 2) AS monthly_maintenance_cost
	FROM maintenance_records
    GROUP BY month_year
) m ON DATE_FORMAT(l.load_date, '%Y-%m') = m.month_year;

-- Route & Customer Profitability:- Merge loads and routes
# =============================================================================
CREATE VIEW route_customer_profitability AS
SELECT
	l.load_id,
	l.customer_id,
	l.route_id,
	c.customer_name,
	l.load_date,
	l.load_type,
	l.revenue,
	l.booking_type,
	CONCAT(r.origin_state, "-", r.destination_state) AS routes,
	r.typical_distance_miles,
	ROUND(l.revenue/r.typical_distance_miles, 2) AS revenue_per_mile
FROM loads l
LEFT JOIN routes r  ON l.route_id = r.route_id
LEFT JOIN customers c ON l.customer_id = c.customer_id;

-- Fleet & Asset Utilization- Truck Performance:- Merge truck_utilization_metrics and trucks
# =============================================================================
CREATE VIEW truck_performance AS
SELECT
	tu.truck_id,
    tu.`month`,
    tu.total_miles,
    tu.total_revenue,
    tu.maintenance_cost,
    t.model_year,
    t.acquisition_date,
    t.`status`,
    TIMESTAMPDIFF(YEAR, t.acquisition_date, CURDATE()) AS truck_age
FROM truck_utilization_metrics tu
LEFT JOIN trucks t ON tu.truck_id = t.truck_id;

-- Fleet & Asset Utilization- Revenue per Truck:- Merge trips and loads
# =============================================================================
CREATE VIEW revenue_per_Truck AS
SELECT 
	tr.trip_id,
	tr.truck_id,
	tr.load_id,
	l.revenue
FROM trips tr
LEFT JOIN loads l ON tr.load_id = l.load_id;

-- Fleet & Asset- Trailer Utilization:- Merge trips and trailers
# =============================================================================
CREATE VIEW trailer_utilization AS
SELECT
	tr.trip_id,
    tr.trailer_id,
    COALESCE(ta.trailer_type, "Others") AS trailer_type,
    ta.`status`,
    l.revenue
FROM trips tr
LEFT JOIN trailers ta ON tr.trailer_id = ta.trailer_id
LEFT JOIN loads l ON tr.load_id = l.load_id;

--  Driver Performance and Safety:- Merge driver_monthly_metrics, drivers and safety_incidents
# =============================================================================
CREATE VIEW driver_performance_safety AS
WITH revenue_tier AS (
	SELECT
		driver_id,
        SUM(total_revenue) AS revenue
	FROM driver_monthly_metrics
    GROUP BY driver_id
),
driver_tier AS(
	SELECT
		driver_id,
        revenue,
        NTILE(3) OVER (ORDER BY revenue DESC) AS tier_rank
	FROM revenue_tier
)
SELECT
	dr.driver_id,
    CONCAT(d.first_name, " ", d.last_name) AS full_name,
    dr.`month`,
    dr.trips_completed,
    dr.on_time_delivery_rate,
    dr.average_mpg,
    dr.total_miles,
    dr.total_revenue,
    d.hire_date,
    CASE dt.tier_rank
		WHEN 1 THEN 'Top Performer'
        WHEN 2 THEN 'Mid Performer'
        WHEN 3 THEN 'Low Performer'
	END AS performance_tier,
    dt.revenue,
    COALESCE(s.total_incidents, 0) AS total_incidents,
    COALESCE(s.total_damage_costs, 0) AS total_damage_costs
FROM driver_monthly_metrics dr
LEFT JOIN drivers d ON dr.driver_id = d.driver_id
LEFT JOIN(
	SELECT
		driver_id,
		COUNT(incident_id) AS total_incidents,
        SUM(claim_amount) AS total_damage_costs
	FROM safety_incidents
    GROUP BY driver_id
) s ON dr.driver_id = s.driver_id
LEFT JOIN driver_tier dt ON dr.driver_id = dt.driver_id
ORDER BY dt.revenue DESC;
;
-- Fuel & Maintenance Cost Control- Fuel Cost:- Merge fuel_purchases, trips, loads and routes
# =============================================================================
CREATE VIEW fuel_cost AS
SELECT
	f.fuel_purchase_id,
    f.trip_id,
    f.truck_id,
    l.route_id,
    f.price_per_gallon,
    f.total_cost,
    f.location_state,
    f.purchase_date,
    CONCAT(r.origin_state, "-", r.destination_state) AS route,
    r.typical_distance_miles,
    ROUND(f.total_cost/r.typical_distance_miles, 2) AS fuel_cost_per_mile
FROM fuel_purchases f
LEFT JOIN trips t ON f.trip_id = t.trip_id
LEFT JOIN loads l ON t.load_id = l.load_id
LEFT JOIN routes r ON l.route_id = r.route_id;

-- Fuel & Maintenance Cost Control- Maintenance:- Use maintenance_records
# =============================================================================
CREATE VIEW maintenance AS
SELECT
	maintenance_id,
    truck_id,
    maintenance_date,
    total_cost,
    maintenance_type,
    downtime_hours
FROM maintenance_records;

-- Safety Metrics and Compliance:- Merge safety_incidents, trips, loads, routes, drivers
# =============================================================================
CREATE VIEW safety_metrics_compliance AS
SELECT
	s.incident_id,
    s.trip_id,
    s.driver_id,
    s.truck_id,
    s.incident_date,
    s.incident_type,
    s.claim_amount,
    s.preventable_flag,
	t.load_id,
    l.route_id,
    CONCAT(r.origin_state, "-", r.destination_state) AS route,
    CONCAT(d.first_name, " ", d.last_name) AS driver_name
FROM safety_incidents s
LEFT JOIN trips t ON s.trip_id = t.trip_id
LEFT JOIN loads l ON t.load_id = l.load_id
LEFT JOIN routes r ON l.route_id = r.route_id
LEFT JOIN drivers d ON s.driver_id = d.driver_id;

-- Seasonal Patterns & Demand Trends:- Merge loads, fuel_purchases, maintenance_records and trucks
# =============================================================================
CREATE VIEW seasonal_patterns_demand_trends AS
SELECT
	l.load_id,
    l.route_id,
    l.customer_id,
	t.trip_id,
	t.driver_id,
    CONCAT(r.origin_state, "-", r.destination_state) AS route,
    l.revenue,
    l.load_date,
    l.booking_type,
    t.fuel_gallons_used,
    f.total_fuel_cost,
    f.avg_price_per_gallon,
    m.total_maintenance_cost,
    m.maintenance_count
FROM loads l
LEFT JOIN trips t ON l.load_id = t.load_id
LEFT JOIN (
	SELECT
		trip_id,
        ROUND(SUM(total_cost), 2) AS total_fuel_cost,
        ROUND(AVG(price_per_gallon), 2) AS avg_price_per_gallon
	FROM fuel_purchases
    GROUP BY trip_id
) f ON t.trip_id = f.trip_id
LEFT JOIN (
	SELECT
		truck_id,
        ROUND(SUM(total_cost), 2) AS total_maintenance_cost,
        COUNT(maintenance_id) AS maintenance_count
	FROM maintenance_records
    GROUP BY truck_id
) m ON t.truck_id = m.truck_id
LEFT JOIN routes r ON l.route_id = r.route_id;
		
	
    