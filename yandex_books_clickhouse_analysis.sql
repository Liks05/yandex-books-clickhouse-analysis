-- Задание №1
SELECT
	usage_geo_id_name AS regions,
	toInt32(round(sum(hours))) AS total_duration,
	toInt32(round(
		sumIf(hours, usage_platform_ru = 'Букмейт iOS')
	)) AS ios,
	round(
    100.0 * sumIf(hours, usage_platform_ru = 'Букмейт iOS') / sum(hours),
    2) AS ios_per,
	toInt32(round(
			sumIf(hours, usage_platform_ru = 'Букмейт Android')
	)) AS android,
	round(
    100.0 * sumIf(hours, usage_platform_ru = 'Букмейт Android') / sum(hours),
    2) AS android_per
FROM source_db.audition
WHERE usage_country_name = 'Россия'
	AND usage_geo_id_name NOT ILIKE '%округ%'
	AND usage_platform_ru IN (
		'Букмейт iOS', 
		'Букмейт Android'
		)
GROUP BY regions
ORDER BY total_duration DESC 
LIMIT 20;

-- Задание №2
SELECT 
	main_content_name,
	main_author_name,
	round(sum(hours),2) AS total_hours,
	round(
		avgIf(hours, main_content_type = 'Book'),
	2) AS avg_book_hours,
	round(
		avgIf(hours, main_content_type = 'Audiobook'),
	2) AS avg_audiobook_hours
FROM source_db.content
JOIN source_db.audition USING(main_content_id)
WHERE usage_platform_ru IN (
	'Букмейт iOS', 
	'Букмейт Android')
	AND main_content_type IN (
	'Book', 
	'Audiobook')
GROUP BY main_content_name, main_author_name
HAVING countIf(main_content_type = 'Book') > 0
	AND countIf(main_content_type = 'Audiobook') > 0
ORDER BY total_hours DESC 
LIMIT 5 

-- Задание №3
SELECT
	main_author_name AS author_name,
	round(
		sumIf(
			hours, 
			main_content_type = 'Book'),
	2) AS total_reading_hours,
	uniqExactIf(main_content_id, main_content_type = 'Book') AS unique_books_count,
	round(
		avgIf(
			hours, 
			main_content_type = 'Audiobook' 
			AND  usage_platform_ru IN ('Букмейт iOS', 'Букмейт Android')),
	2) AS avg_audiobook_hours
FROM source_db.content
JOIN source_db.audition USING(main_content_id)
WHERE usage_platform_ru IN (
	'Букмейт iOS', 
	'Букмейт Android', 
	'Букмейт Web')
GROUP BY author_name
HAVING countIf(main_content_type = 'Audiobook') > 0
ORDER BY total_reading_hours DESC 
LIMIT 10;

-- Задание 4 
WITH users_df AS (
	SELECT
		puid, 
		sumIf(hours, main_content_type = 'Book') AS reading,
		sumIf(hours, main_content_type = 'Audiobook') AS listen,
		sumIf(hours, usage_platform_ru = 'Букмейт iOS') AS ios_time,
		sumIf(hours, usage_platform_ru = 'Букмейт Android') AS android_time
	FROM source_db.content
	JOIN source_db.audition USING(main_content_id)
	WHERE usage_platform_ru IN (
		'Букмейт iOS',
		'Букмейт Android')
	GROUP BY puid 
	HAVING reading + listen > 0),
users_df2 AS (
	SELECT 
		puid,
		multiIf(
			reading / (reading + listen) >= 0.7, 'Читатель',
			listen / (reading + listen) >= 0.7, 'Слушатель',
			'Оба') AS segment,
		If(ios_time > android_time, 'IOS', 'Android') AS platform
	FROM users_df),
result AS (
	SELECT
		segment,
		platform,
		count(puid) AS count_users
	FROM users_df2 
	GROUP BY 1,2)
SELECT
    platform, 
    sumIf(count_users, segment = 'Читатель') AS readers,
    sumIf(count_users, segment = 'Слушатель') AS listeners,
    sumIf(count_users, segment = 'Оба') AS both_users,
    round(readers / nullIf(listeners, 0), 2) AS readers_to_listeners
FROM result
GROUP BY platform;

-- Задание №5
WITH day_of_week_totals AS (
	SELECT
		toDayOfWeek(msk_business_dt_str) AS day_of_week,
		main_content_type AS content_type,
		sum(hours) AS total_hours
	FROM source_db.audition
	JOIN source_db.content USING(main_content_id)
	WHERE usage_platform_ru IN (
		'Букмейт iOS', 
		'Букмейт Android', 
		'Букмейт Web')
	AND content_type IN ('Book', 'Audiobook')
	GROUP BY day_of_week, content_type),
content_averages AS (
	SELECT
		content_type,
		day_of_week,
		total_hours,
		avgIf(total_hours, day_of_week <= 5)
			OVER (PARTITION BY content_type) AS hours_workday,
		avgIf(total_hours, day_of_week > 5)
			OVER (PARTITION BY content_type) AS hours_weekend
	FROM day_of_week_totals )
SELECT
 content_type,
 day_of_week,
 toInt32(round(total_hours)) AS "Часы за день недели",
 toInt32(round(hours_workday)) AS "Рабочий",
 toInt32(round(hours_weekend)) AS "Выходной",
 toInt32(round(hours_weekend - hours_workday)) AS "Разность"
FROM content_averages
ORDER BY content_type, day_of_week

-- Задание 6 
WITH single_platform_users AS (
    SELECT
        puid
    FROM source_db.audition
    WHERE usage_platform_ru IN (
        'Букмейт iOS',
        'Букмейт Android'
    )
    GROUP BY puid
    HAVING uniqExact(usage_platform_ru) = 1),
users_versions AS (
	SELECT
		puid,
		usage_platform_ru,
		argMax(app_version, msk_business_dt_str) AS v_us
	FROM source_db.audition
	WHERE usage_platform_ru IN (
		'Букмейт iOS', 
		'Букмейт Android')
		AND puid IN (
            SELECT puid
            FROM single_platform_users)
	GROUP BY puid, usage_platform_ru),
platform_versions AS (
	SELECT
		usage_platform_ru,
		max(app_version) AS v_pl
	FROM source_db.audition
	WHERE usage_platform_ru IN (
		'Букмейт iOS', 
		'Букмейт Android')
	GROUP BY usage_platform_ru )
SELECT
	usage_platform_ru,
	count() AS total_users,
	countIf(v_us = v_pl) AS updated_users,
	round(countIf(v_us = v_pl) / count() * 100, 2) AS updated_users_percent
FROM users_versions
JOIN platform_versions USING (usage_platform_ru)
GROUP BY usage_platform_ru;

-- Задание №7
WITH events_history AS (
	SELECT
		puid,
		usage_platform_ru,
		app_version,
		row_number() over(
			PARTITION BY puid
			ORDER BY msk_business_dt_str, audition_id) AS event_num,
		lagInFrame(app_version, 1) OVER (
			PARTITION BY puid
			ORDER BY msk_business_dt_str, audition_id
			ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING)
			AS previous_version
	FROM source_db.audition
    WHERE usage_platform_ru IN (
        'Букмейт iOS',
        'Букмейт Android'))
 SELECT 
 	usage_platform_ru AS platform,
 	round(countIf(
 		event_num > 1
 		AND app_version != previous_version)
 		/ uniqExact(puid),
 		2) AS update_rate
 FROM events_history 
 GROUP BY platform 

-- Задание №8 

SELECT
	uniqExact(main_content_id) AS magic_books_count
FROM source_db.content
WHERE has(published_topic_title_list, 'Магия')

-- Задание №9

SELECT
	uniqExact(main_content_id) AS books_count
FROM source_db.content
WHERE main_content_name ILIKE '%магия%'
	AND NOT has(published_topic_title_list, 'Магия')
	AND NOT has(published_topic_title_list, 'Художественная литература')

-- Задание №10
SELECT
	round(
		avgIf(
			length(published_topic_title_list),
			has(published_topic_title_list, 'Магия')
		), 
	2) AS avg_magic,
	round(
		avg(length(published_topic_title_list)), 
	2) AS avg_catalog,
	round(
		countIf(length(published_topic_title_list) > 4)
		/ count() * 100,
	2) AS pct_over_4,
	round(
		countIf(length(published_topic_title_list) < 3)
		/ count() * 100,
	2) AS pct_under_3
FROM source_db.content

-- Задание №11

WITH coeff AS (
	SELECT
		usage_country_name AS country,
		usage_platform_ru AS platform,
		round(
			stddevSamp(hours_sessions_long) / avg(hours_sessions_long),
		2) AS coeff_var
	FROM source_db.audition
	WHERE usage_platform_ru IN (
		'Букмейт iOS', 
		'Букмейт Android')
	GROUP BY country, platform
	HAVING avg(hours_sessions_long) > 0
		AND count() > 1) 
SELECT *
FROM coeff 
WHERE country = (
	SELECT country
	FROM coeff
	ORDER BY coeff_var DESC 
	LIMIT 1)
ORDER BY coeff_var DESC 
