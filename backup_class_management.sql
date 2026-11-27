--
-- PostgreSQL database dump
--

\restrict oOUbsdocyNmqX8eRrD10k8ruAfTBEd4wMPI6LEgRDPwvjjsVRJUudugbJMXPqO5

-- Dumped from database version 18.1
-- Dumped by pg_dump version 18.1

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: fn_is_room_free(character varying, character varying, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.fn_is_room_free(p_classroom_id character varying, p_day character varying, p_slot integer) RETURNS boolean
    LANGUAGE plpgsql
    AS $$
BEGIN
    RETURN NOT EXISTS (
        SELECT 1 FROM timetable
        WHERE classroom_id = p_classroom_id AND day_of_week = p_day AND slot_no = p_slot
    );
END;
$$;


--
-- Name: fn_weekly_class_count(character varying); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.fn_weekly_class_count(p_batch_id character varying) RETURNS integer
    LANGUAGE plpgsql
    AS $$
DECLARE v_group_id VARCHAR; v_count INT;
BEGIN
    SELECT group_id INTO v_group_id FROM batch WHERE batch_id = p_batch_id;
    SELECT COUNT(*) INTO v_count FROM timetable
    WHERE batch_id = p_batch_id OR (group_id = v_group_id AND session_type = 'L');
    RETURN v_count;
END;
$$;


--
-- Name: sp_book_room(character varying, character varying, date, time without time zone, time without time zone, text); Type: PROCEDURE; Schema: public; Owner: -
--

CREATE PROCEDURE public.sp_book_room(IN p_faculty_code character varying, IN p_classroom_id character varying, IN p_date date, IN p_start time without time zone, IN p_end time without time zone, IN p_reason text DEFAULT ''::text)
    LANGUAGE plpgsql
    AS $$
            BEGIN
                -- Only validate faculty code if it was provided
                IF p_faculty_code IS NOT NULL THEN
                    IF NOT EXISTS (SELECT 1 FROM instructor WHERE faculty_code = p_faculty_code) THEN
                        RAISE EXCEPTION 'Faculty code % not found', p_faculty_code;
                    END IF;
                END IF;

                INSERT INTO booking_request (faculty_code, classroom_id, booking_date, start_time, end_time, reason)
                VALUES (p_faculty_code, p_classroom_id, p_date, p_start, p_end, p_reason);

                RAISE NOTICE 'Booking created for room % on %', p_classroom_id, p_date;
            END;
            $$;


--
-- Name: sp_common_free_slots(character varying, character varying); Type: PROCEDURE; Schema: public; Owner: -
--

CREATE PROCEDURE public.sp_common_free_slots(IN p_batch1 character varying, IN p_batch2 character varying)
    LANGUAGE plpgsql
    AS $$
DECLARE r RECORD;
BEGIN
    RAISE NOTICE 'Common free slots for % and %:', p_batch1, p_batch2;
    FOR r IN
        WITH occupied AS (
            SELECT day_of_week, slot_no FROM timetable WHERE batch_id = p_batch1
            UNION
            SELECT day_of_week, slot_no FROM timetable t JOIN batch b ON b.group_id=t.group_id
            WHERE b.batch_id = p_batch1 AND t.session_type = 'L'
            UNION
            SELECT day_of_week, slot_no FROM timetable WHERE batch_id = p_batch2
            UNION
            SELECT day_of_week, slot_no FROM timetable t JOIN batch b ON b.group_id=t.group_id
            WHERE b.batch_id = p_batch2 AND t.session_type = 'L'
        ),
        all_slots AS (SELECT DISTINCT day_of_week, slot_no, start_time FROM timetable)
        SELECT day_of_week, slot_no, start_time FROM all_slots
        WHERE (day_of_week, slot_no) NOT IN (SELECT day_of_week, slot_no FROM occupied)
        ORDER BY day_of_week, slot_no
    LOOP
        RAISE NOTICE '  % | Slot % | %', r.day_of_week, r.slot_no, r.start_time;
    END LOOP;
END;
$$;


--
-- Name: trg_booking_conflict(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.trg_booking_conflict() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM booking_request
        WHERE classroom_id = NEW.classroom_id
          AND booking_date = NEW.booking_date
          AND status      <> 'REJECTED'
          AND NOT (NEW.end_time <= start_time OR NEW.start_time >= end_time)
          AND booking_id  <> COALESCE(NEW.booking_id, -1)
    ) THEN
        RAISE EXCEPTION 'Room % already has a booking at that time', NEW.classroom_id;
    END IF;
    RETURN NEW;
END;
$$;


--
-- Name: trg_prevent_room_double_booking(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.trg_prevent_room_double_booking() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM timetable
        WHERE classroom_id = NEW.classroom_id
          AND day_of_week  = NEW.day_of_week
          AND slot_no      = NEW.slot_no
          AND timetable_id <> COALESCE(NEW.timetable_id, -1)
    ) THEN
        RAISE EXCEPTION 'Room % is already booked on % slot %',
            NEW.classroom_id, NEW.day_of_week, NEW.slot_no;
    END IF;
    RETURN NEW;
END;
$$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: batch; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.batch (
    batch_id character varying(6) NOT NULL,
    group_id character varying(4) NOT NULL,
    section character varying(4) NOT NULL,
    year integer NOT NULL,
    branch character varying(10) NOT NULL
);


--
-- Name: booking_batch; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.booking_batch (
    booking_id integer NOT NULL,
    batch_id character varying(6) NOT NULL
);


--
-- Name: booking_request; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.booking_request (
    booking_id integer NOT NULL,
    faculty_code character varying(10),
    classroom_id character varying(20) NOT NULL,
    booking_date date NOT NULL,
    start_time time without time zone NOT NULL,
    end_time time without time zone NOT NULL,
    status character varying(10) DEFAULT 'PENDING'::character varying NOT NULL,
    reason text,
    CONSTRAINT booking_request_status_check CHECK (((status)::text = ANY ((ARRAY['PENDING'::character varying, 'APPROVED'::character varying, 'REJECTED'::character varying])::text[])))
);


--
-- Name: booking_request_booking_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.booking_request_booking_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: booking_request_booking_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.booking_request_booking_id_seq OWNED BY public.booking_request.booking_id;


--
-- Name: classroom; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.classroom (
    classroom_id character varying(20) NOT NULL,
    capacity integer,
    block character varying(40) NOT NULL
);


--
-- Name: classroom_unassigned; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.classroom_unassigned (
    classroom_id character varying(50) NOT NULL,
    capacity integer,
    block character varying(50),
    removed_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
    reason text DEFAULT 'Temporarily removed: No classes scheduled in master combined timetable'::text
);


--
-- Name: course; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.course (
    course_id character varying(6) NOT NULL,
    course_name character varying(120) NOT NULL,
    lecture_hrs integer,
    tutorial_hrs integer,
    practical_hrs integer,
    credits numeric(4,1),
    department character varying(60) DEFAULT 'First Year'::character varying
);


--
-- Name: course_elective; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.course_elective (
    elective_id integer NOT NULL,
    course_id character varying(10) NOT NULL,
    program character varying(20) NOT NULL,
    basket_name character varying(50) NOT NULL,
    focus_area character varying(100),
    bucket_name character varying(150),
    elective_type character varying(20) DEFAULT 'MAIN'::character varying,
    semester integer,
    elective_label character varying(50)
);


--
-- Name: course_elective_elective_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.course_elective_elective_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: course_elective_elective_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.course_elective_elective_id_seq OWNED BY public.course_elective.elective_id;


--
-- Name: instructor; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.instructor (
    faculty_code character varying(50) NOT NULL,
    full_name character varying(100),
    email character varying(100),
    phone_no character varying(15),
    department character varying(60),
    role character varying(30)
);


--
-- Name: lecture_group; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.lecture_group (
    group_id character varying(4) NOT NULL,
    year integer NOT NULL,
    branch character varying(10) NOT NULL
);


--
-- Name: timetable; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.timetable (
    timetable_id integer NOT NULL,
    group_id character varying(4),
    batch_id character varying(6),
    classroom_id character varying(20),
    course_id character varying(6) NOT NULL,
    session_type character(1) NOT NULL,
    faculty_code character varying(50),
    day_of_week character varying(10) NOT NULL,
    slot_no integer NOT NULL,
    start_time time without time zone NOT NULL,
    end_time time without time zone NOT NULL,
    status character varying(30),
    CONSTRAINT chk_level CHECK ((((session_type = 'L'::bpchar) AND (group_id IS NOT NULL) AND (batch_id IS NULL)) OR ((session_type = ANY (ARRAY['T'::bpchar, 'P'::bpchar])) AND (batch_id IS NOT NULL) AND (group_id IS NULL)))),
    CONSTRAINT timetable_day_of_week_check CHECK (((day_of_week)::text = ANY ((ARRAY['MONDAY'::character varying, 'TUESDAY'::character varying, 'WEDNESDAY'::character varying, 'THURSDAY'::character varying, 'FRIDAY'::character varying, 'SATURDAY'::character varying])::text[]))),
    CONSTRAINT timetable_session_type_check CHECK ((session_type = ANY (ARRAY['L'::bpchar, 'T'::bpchar, 'P'::bpchar]))),
    CONSTRAINT timetable_slot_no_check CHECK (((slot_no >= 1) AND (slot_no <= 14)))
);


--
-- Name: timetable_timetable_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.timetable_timetable_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: timetable_timetable_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.timetable_timetable_id_seq OWNED BY public.timetable.timetable_id;


--
-- Name: v_room_occupancy; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_room_occupancy AS
 SELECT t.classroom_id,
    cl.block,
    cl.capacity,
    t.day_of_week,
    t.slot_no,
    t.start_time,
    t.end_time,
    count(*) AS classes_in_slot
   FROM (public.timetable t
     JOIN public.classroom cl ON (((cl.classroom_id)::text = (t.classroom_id)::text)))
  GROUP BY t.classroom_id, cl.block, cl.capacity, t.day_of_week, t.slot_no, t.start_time, t.end_time;


--
-- Name: v_timetable_full; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_timetable_full AS
 SELECT t.timetable_id,
    t.group_id,
    NULL::character varying AS batch_id,
    lg.branch,
    t.day_of_week,
    t.slot_no,
    t.start_time,
    t.end_time,
    c.course_id,
    c.course_name,
    t.session_type,
    t.classroom_id,
    cl.block,
    cl.capacity,
    t.faculty_code,
    COALESCE(i.full_name, t.faculty_code) AS faculty_name,
    t.status
   FROM ((((public.timetable t
     JOIN public.lecture_group lg ON (((lg.group_id)::text = (t.group_id)::text)))
     JOIN public.course c ON (((c.course_id)::text = (t.course_id)::text)))
     LEFT JOIN public.classroom cl ON (((cl.classroom_id)::text = (t.classroom_id)::text)))
     LEFT JOIN public.instructor i ON (((i.faculty_code)::text = (t.faculty_code)::text)))
  WHERE (t.session_type = 'L'::bpchar)
UNION ALL
 SELECT t.timetable_id,
    b.group_id,
    t.batch_id,
    b.branch,
    t.day_of_week,
    t.slot_no,
    t.start_time,
    t.end_time,
    c.course_id,
    c.course_name,
    t.session_type,
    t.classroom_id,
    cl.block,
    cl.capacity,
    t.faculty_code,
    COALESCE(i.full_name, t.faculty_code) AS faculty_name,
    t.status
   FROM ((((public.timetable t
     JOIN public.batch b ON (((b.batch_id)::text = (t.batch_id)::text)))
     JOIN public.course c ON (((c.course_id)::text = (t.course_id)::text)))
     LEFT JOIN public.classroom cl ON (((cl.classroom_id)::text = (t.classroom_id)::text)))
     LEFT JOIN public.instructor i ON (((i.faculty_code)::text = (t.faculty_code)::text)))
  WHERE (t.session_type = ANY (ARRAY['T'::bpchar, 'P'::bpchar]));


--
-- Name: booking_request booking_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.booking_request ALTER COLUMN booking_id SET DEFAULT nextval('public.booking_request_booking_id_seq'::regclass);


--
-- Name: course_elective elective_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.course_elective ALTER COLUMN elective_id SET DEFAULT nextval('public.course_elective_elective_id_seq'::regclass);


--
-- Name: timetable timetable_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.timetable ALTER COLUMN timetable_id SET DEFAULT nextval('public.timetable_timetable_id_seq'::regclass);


--
-- Data for Name: batch; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.batch (batch_id, group_id, section, year, branch) FROM stdin;
3P1A	3P1	B	3	COSE
3P1B	3P1	B	3	COSE
3P1C	3P1	B	3	COSE
3P1D	3P1	B	3	COSE
2X1A	2X1	B	2	AIML
2X1B	2X1	B	2	AIML
2X1C	2X1	B	2	AIML
2X1D	2X1	B	2	AIML
2X2A	2X2	B	2	AIML
2X2B	2X2	B	2	AIML
2X2C	2X2	B	2	AIML
2X2D	2X2	B	2	AIML
2X2E	2X2	B	2	AIML
3X1D	3X1	B	3	AIML
3X1E	3X1	B	3	AIML
1X1A	1X1	A	1	AIML
1X1B	1X1	A	1	AIML
1X1C	1X1	A	1	AIML
1X1D	1X1	A	1	AIML
1X2A	1X2	A	1	AIML
1X2B	1X2	A	1	AIML
1X2C	1X2	A	1	AIML
1X2D	1X2	A	1	AIML
1A1A	1A1	A	1	GROUP A
1A1B	1A1	A	1	GROUP A
1A1C	1A1	A	1	GROUP A
1A1D	1A1	A	1	GROUP A
1A1E	1A1	A	1	GROUP A
1A1F	1A1	A	1	GROUP A
1A1G	1A1	A	1	GROUP A
1A1H	1A1	A	1	GROUP A
1A2A	1A2	A	1	GROUP A
1A2B	1A2	A	1	GROUP A
1A2C	1A2	A	1	GROUP A
1A2D	1A2	A	1	GROUP A
1A2E	1A2	A	1	GROUP A
1A2F	1A2	A	1	GROUP A
1A2G	1A2	A	1	GROUP A
1A2H	1A2	A	1	GROUP A
1A3A	1A3	A	1	GROUP A
1A3B	1A3	A	1	GROUP A
1A3C	1A3	A	1	GROUP A
1A3D	1A3	A	1	GROUP A
1A3E	1A3	A	1	GROUP A
1A3F	1A3	A	1	GROUP A
1A3G	1A3	A	1	GROUP A
1A3H	1A3	A	1	GROUP A
1A4A	1A4	A	1	GROUP A
1A4B	1A4	A	1	GROUP A
1A4C	1A4	A	1	GROUP A
1A4D	1A4	A	1	GROUP A
1A4E	1A4	A	1	GROUP A
1A5A	1A5	A	1	GROUP A
1A5B	1A5	A	1	GROUP A
1A5C	1A5	A	1	GROUP A
1A5D	1A5	A	1	GROUP A
1A5E	1A5	A	1	GROUP A
1A6A	1A6	A	1	GROUP A
1A6B	1A6	A	1	GROUP A
1A6C	1A6	A	1	GROUP A
1A6D	1A6	A	1	GROUP A
1A6E	1A6	A	1	GROUP A
1A7A	1A7	A	1	GROUP A
1A7B	1A7	A	1	GROUP A
1A7C	1A7	A	1	GROUP A
1A7D	1A7	A	1	GROUP A
1A7E	1A7	A	1	GROUP A
1A8A	1A8	A	1	GROUP A
1A8B	1A8	A	1	GROUP A
1A8C	1A8	A	1	GROUP A
1A8D	1A8	A	1	GROUP A
1A8E	1A8	A	1	GROUP A
1A9A	1A9	A	1	GROUP A
1A9B	1A9	A	1	GROUP A
1A9C	1A9	A	1	GROUP A
1A9D	1A9	A	1	GROUP A
1A9E	1A9	A	1	GROUP A
1C1A	1C1	A	1	COE
1C1B	1C1	A	1	COE
1C1C	1C1	A	1	COE
1C1D	1C1	A	1	COE
1C1E	1C1	A	1	COE
1B1A	1B1	B	1	GROUP B
1B1B	1B1	B	1	GROUP B
1B1C	1B1	B	1	GROUP B
1B1D	1B1	B	1	GROUP B
1B1E	1B1	B	1	GROUP B
1B1F	1B1	B	1	GROUP B
1B1G	1B1	B	1	GROUP B
1B1H	1B1	B	1	GROUP B
1B2A	1B2	B	1	GROUP B
1B2B	1B2	B	1	GROUP B
1B2C	1B2	B	1	GROUP B
1B2D	1B2	B	1	GROUP B
1B2E	1B2	B	1	GROUP B
1B2F	1B2	B	1	GROUP B
1B2G	1B2	B	1	GROUP B
1B2H	1B2	B	1	GROUP B
1B3A	1B3	B	1	GROUP B
1B3B	1B3	B	1	GROUP B
1B3C	1B3	B	1	GROUP B
1B3D	1B3	B	1	GROUP B
1B3E	1B3	B	1	GROUP B
1B3F	1B3	B	1	GROUP B
1B3G	1B3	B	1	GROUP B
1B3H	1B3	B	1	GROUP B
1B4A	1B4	B	1	GROUP B
1B4B	1B4	B	1	GROUP B
1B4C	1B4	B	1	GROUP B
1B4D	1B4	B	1	GROUP B
1B4E	1B4	B	1	GROUP B
1B5A	1B5	B	1	GROUP B
1B5B	1B5	B	1	GROUP B
1B5C	1B5	B	1	GROUP B
1B5D	1B5	B	1	GROUP B
1B5E	1B5	B	1	GROUP B
1B6A	1B6	B	1	GROUP B
1B6B	1B6	B	1	GROUP B
1B6C	1B6	B	1	GROUP B
1B6D	1B6	B	1	GROUP B
1B6E	1B6	B	1	GROUP B
1B7A	1B7	B	1	GROUP B
1B7B	1B7	B	1	GROUP B
1B7C	1B7	B	1	GROUP B
1B7D	1B7	B	1	GROUP B
1B7E	1B7	B	1	GROUP B
1B8A	1B8	B	1	GROUP B
1B8B	1B8	B	1	GROUP B
1B8C	1B8	B	1	GROUP B
1B8D	1B8	B	1	GROUP B
1B8E	1B8	B	1	GROUP B
1B9A	1B9	B	1	GROUP B
1B9B	1B9	B	1	GROUP B
1B9C	1B9	B	1	GROUP B
1B9D	1B9	B	1	GROUP B
1B9E	1B9	B	1	GROUP B
1G1A	1G1	B	1	BT
1G1B	1G1	B	1	BT
1G1C	1G1	B	1	BT
1G1D	1G1	B	1	BT
1J1A	1J1	B	1	BME
1R1A	1R1	B	1	COBS
1R1B	1R1	B	1	COBS
1R1C	1R1	B	1	COBS
1D1A	1D1	B	1	ELE
1D1B	1D1	B	1	ELE
1D1C	1D1	B	1	ELE
1D1D	1D1	B	1	ELE
1D1E	1D1	B	1	ELE
2E1A	2E1	A	2	EIC
2E1B	2E1	A	2	EIC
2E1C	2E1	A	2	EIC
2E1D	2E1	A	2	EIC
2D1A	2D1	A	2	ELE
2D1B	2D1	A	2	ELE
2D1C	2D1	A	2	ELE
2D1D	2D1	A	2	ELE
2S1A	2S1	A	2	EEC
2S1B	2S1	A	2	EEC
2S1C	2S1	A	2	EEC
2S1D	2S1	A	2	EEC
2S1E	2S1	A	2	EEC
2H1A	2H1	A	2	MEE
2H1B	2H1	A	2	MEE
2H1C	2H1	A	2	MEE
2H2A	2H2	A	2	MEE
2H2B	2H2	A	2	MEE
2H2C	2H2	A	2	MEE
2W1A	2H2	A	2	MEE
2W1B	2H2	A	2	MEE
2W1C	2H2	A	2	MEE
2W1D	2H2	A	2	MEE
2I1A	2I1	A	2	MEC
2I1B	2I1	A	2	MEC
2I1C	2I1	A	2	MEC
2I1D	2I1	A	2	MEC
2A1A	2A1	A	2	CHE
2A1B	2A1	A	2	CHE
2G1A	2G1	A	2	BT
2G1B	2G1	A	2	BT
2G1C	2G1	A	2	BT
2G1D	2G1	A	2	BT
2J1A	2J1	A	2	BME
2U1A	2U1	A	2	CCA
2B1A	2B1	A	2	CIE
2B1B	2B1	A	2	CIE
2B1C	2B1	A	2	CIE
2F1A	2F1	A	2	ECE
2F1B	2F1	A	2	ECE
2F1C	2F1	A	2	ECE
2F2A	2F2	A	2	ECE
2F2B	2F2	A	2	ECE
2F2C	2F2	A	2	ECE
2F3A	2F3	A	2	ECE
2F3B	2F3	A	2	ECE
2F3C	2F3	A	2	ECE
2V1A	2V1	A	2	EVD
2V1B	2V1	A	2	EVD
2V1C	2V1	A	2	EVD
2V1D	2V1	A	2	EVD
2O1A	2O1	A	2	ENC
2O1B	2O1	A	2	ENC
2O1C	2O1	A	2	ENC
2O1D	2O1	A	2	ENC
2O1E	2O1	A	2	ENC
2O2A	2O2	A	2	ENC
2O2B	2O2	A	2	ENC
2O2C	2O2	A	2	ENC
2O2D	2O2	A	2	ENC
2O2E	2O2	A	2	ENC
2O3A	2O3	A	2	ENC
2O3B	2O3	A	2	ENC
2O3C	2O3	A	2	ENC
2O3D	2O3	A	2	ENC
2C1A	2C1	B	2	COE
2C1B	2C1	B	2	COE
2C1C	2C1	B	2	COE
2C1D	2C1	B	2	COE
2C1E	2C1	B	2	COE
2C1F	2C1	B	2	COE
2C1G	2C1	B	2	COE
2C1H	2C1	B	2	COE
2C2A	2C2	B	2	COE
2C2B	2C2	B	2	COE
2C2C	2C2	B	2	COE
2C2D	2C2	B	2	COE
2C2E	2C2	B	2	COE
2C3A	2C3	B	2	COE
2C3B	2C3	B	2	COE
2C3C	2C3	B	2	COE
2C3D	2C3	B	2	COE
2C3E	2C3	B	2	COE
2C4A	2C4	B	2	COE
2C4B	2C4	B	2	COE
2C4C	2C4	B	2	COE
2C4D	2C4	B	2	COE
2C4E	2C4	B	2	COE
2C5A	2C5	B	2	COE
2C5B	2C5	B	2	COE
2C5C	2C5	B	2	COE
2C5D	2C5	B	2	COE
2C5E	2C5	B	2	COE
2C6A	2C6	B	2	COE
2C6B	2C6	B	2	COE
2C6C	2C6	B	2	COE
2C6D	2C6	B	2	COE
2C6E	2C6	B	2	COE
2C7A	2C7	B	2	COE
2C7B	2C7	B	2	COE
2C7C	2C7	B	2	COE
2C7D	2C7	B	2	COE
2C7E	2C7	B	2	COE
2C8A	2C8	B	2	COE
2C8B	2C8	B	2	COE
2Q4A	2C8	B	2	COE
2Q4B	2C8	B	2	COE
2 UOQ	2C8	B	2	COE
2 UNSW	2C8	B	2	COE
2 TCD	2C8	B	2	COE
2Q1A	2Q1	B	2	COPC
2Q1B	2Q1	B	2	COPC
2Q1C	2Q1	B	2	COPC
2Q1D	2Q1	B	2	COPC
2Q1E	2Q1	B	2	COPC
2Q2A	2Q2	B	2	COPC
2Q2B	2Q2	B	2	COPC
2Q2C	2Q2	B	2	COPC
2Q2D	2Q2	B	2	COPC
2Q2E	2Q2	B	2	COPC
2Q3A	2Q3	B	2	COPC
2Q3B	2Q3	B	2	COPC
2Q3C	2Q3	B	2	COPC
2Q3D	2Q3	B	2	COPC
2Q3E	2Q3	B	2	COPC
2R1A	2R1	B	2	COBS
2R1B	2R1	B	2	COBS
2R1C	2R1	B	2	COBS
3E1A	3E1	A	3	EIC
3E1B	3E1	A	3	EIC
3D1A	3D1	A	3	ELE
3D1B	3D1	A	3	ELE
3D1C	3D1	A	3	ELE
3H1A	3H1	A	3	MEE
3H1B	3H1	A	3	MEE
3H1C	3H1	A	3	MEE
3H2A	3H2	A	3	MEE
3H2B	3H2	A	3	MEE
3H2C	3H2	A	3	MEE
3I1A	3I1	A	3	MEC
3I1B	3I1	A	3	MEC
3I1C	3I1	A	3	MEC
3W1A	3W1	A	3	MEC
3W1B	3W1	A	3	MEC
3W1C	3W1	A	3	MEC
3W1D	3W1	A	3	MEC
3A1A	3A1	A	3	CHE
3A1B	3A1	A	3	CHE
3G1A	3G1	A	3	BT
3G1B	3G1	A	3	BT
3G1C	3G1	A	3	BT
3G1D	3G1	A	3	BT
3B1A	3B1	A	3	CIE
3B1B	3B1	A	3	CIE
3B1C	3B1	A	3	CIE
3U1A	3U1	A	3	CCA
3S1A	3S1	A	3	EEC
3S1B	3S1	A	3	EEC
3S1C	3S1	A	3	EEC
3S1D	3S1	A	3	EEC
3S1E	3S1	A	3	EEC
3J1A	3J1	A	3	BME
3R1A	3R1	A	3	COBS
3R1B	3R1	A	3	COBS
3R1C	3R1	A	3	COBS
3O1A	3O1	A	3	ENC
3O1B	3O1	A	3	ENC
3O1C	3O1	A	3	ENC
3O1D	3O1	A	3	ENC
3O2A	3O2	A	3	ENC
3O2B	3O2	A	3	ENC
3O2C	3O2	A	3	ENC
3O2D	3O2	A	3	ENC
3O3A	3O3	A	3	ENC
3O3B	3O3	A	3	ENC
3O3C	3O3	A	3	ENC
3O3D	3O3	A	3	ENC
3F1A	3F1	A	3	ECE
3F1B	3F1	A	3	ECE
3F1C	3F1	A	3	ECE
3F1D	3F1	A	3	ECE
3F2A	3F2	A	3	ECE
3F2B	3F2	A	3	ECE
3F2C	3F2	A	3	ECE
3F3A	3F3	A	3	ECE
3F3B	3F3	A	3	ECE
3F3C	3F3	A	3	ECE
3V1A	3V1	A	3	EVD
3V1B	3V1	A	3	EVD
3V1C	3V1	A	3	EVD
3C1A	3C1	B	3	COE
3C1B	3C1	B	3	COE
3C1C	3C1	B	3	COE
3C1D	3C1	B	3	COE
3C1E	3C1	B	3	COE
3C1F	3C1	B	3	COE
3C1G	3C1	B	3	COE
3C1H	3C1	B	3	COE
3C2A	3C2	B	3	COE
3C2B	3C2	B	3	COE
3C2C	3C2	B	3	COE
3C2D	3C2	B	3	COE
3C2E	3C2	B	3	COE
3C3A	3C3	B	3	COE
3C3B	3C3	B	3	COE
3C3C	3C3	B	3	COE
3C3D	3C3	B	3	COE
3C3E	3C3	B	3	COE
3C4A	3C4	B	3	COE
3C4B	3C4	B	3	COE
3C4C	3C4	B	3	COE
3C4D	3C4	B	3	COE
3C4E	3C4	B	3	COE
3C5A	3C5	B	3	COE
3C5B	3C5	B	3	COE
3C5C	3C5	B	3	COE
3C5D	3C5	B	3	COE
3C5E	3C5	B	3	COE
3C6A	3C6	B	3	COE
3C6B	3C6	B	3	COE
3C6C	3C6	B	3	COE
3C6D	3C6	B	3	COE
3C6E	3C6	B	3	COE
3C7A	3C7	B	3	COE
3C7B	3C7	B	3	COE
3C7C	3C7	B	3	COE
3C7D	3C7	B	3	COE
3C7E	3C7	B	3	COE
3C81A	3C7	B	3	COE
3C81B	3C7	B	3	COE
3Q1A	3Q1	B	3	COPC
3Q1B	3Q1	B	3	COPC
3Q1C	3Q1	B	3	COPC
3Q1D	3Q1	B	3	COPC
3Q1E	3Q1	B	3	COPC
3Q2A	3Q2	B	3	COPC
3Q2B	3Q2	B	3	COPC
3Q2C	3Q2	B	3	COPC
3Q2D	3Q2	B	3	COPC
3Q2E	3Q2	B	3	COPC
3Q3A	3Q3	B	3	COPC
3Q3B	3Q3	B	3	COPC
3Q3C	3Q3	B	3	COPC
3Q3D	3Q3	B	3	COPC
3Q3E	3Q3	B	3	COPC
3Q4A	LEET	B	3	COPC
4E1A	4E1	A	4	EIC
4E1B	4E1	A	4	EIC
4D1A	4D1	A	4	ELE
4D1B	4D1	A	4	ELE
4S1A	4S1	A	4	EEC
4S1B	4S1	A	4	EEC
4S1C	4S1	A	4	EEC
4J1A	4J1	A	4	BME
4S1D	4S1	A	4	EEC
4S1E	4S1	A	4	EEC
4U1A	4U1	A	4	CCA
4D1C	4D1	A	4	ELE
4D1D	4D1	A	4	ELE
4H1A	4H1	A	4	MEE
4H1B	4H1	A	4	MEE
4H1C	4H1	A	4	MEE
4H2A	4H2	A	4	MEE
4H2B	4H2	A	4	MEE
4H2C	4H2	A	4	MEE
4I1A	4I1	A	4	MEC
4I1B	4I1	A	4	MEC
4I1C	4I1	A	4	MEC
4W1A	4W1	A	4	MEC
4W1B	4W1	A	4	MEC
4W1C	4W1	A	4	MEC
4R1A	4R1	A	4	COBS
4R1B	4R1	A	4	COBS
4R1C	4R1	A	4	COBS
4G1A	4G1	A	4	BT
4G1B	4G1	A	4	BT
4O1A	4O1	A	4	ENC
4O1B	4O1	A	4	ENC
4O1C	4O1	A	4	ENC
4O1D	4O1	A	4	ENC
4O1E	4O1	A	4	ENC
4O1F	4O1	A	4	ENC
4O2A	4O2	A	4	ENC
4O2B	4O2	A	4	ENC
4O2C	4O2	A	4	ENC
4O2D	4O2	A	4	ENC
3X1A	3X1	B	3	AIML
3X1B	3X1	B	3	AIML
3X1C	3X1	B	3	AIML
4O2E	4O2	A	4	ENC
4V1A	4V1	A	4	EVD
4V1B	4V1	A	4	EVD
4V1C	4V1	A	4	EVD
4F1A	4F1	A	4	ECE
4F1B	4F1	A	4	ECE
4F1C	4F1	A	4	ECE
4F1D	4F1	A	4	ECE
4F2A	4F2	A	4	ECE
4F2B	4F2	A	4	ECE
4F2C	4F2	A	4	ECE
4F2D	4F2	A	4	ECE
4C1A	4C1	B	4	COE
4C1B	4C1	B	4	COE
4C1C	4C1	B	4	COE
4C1D	4C1	B	4	COE
4C1E	4C1	B	4	COE
4C1F	4C1	B	4	COE
4C1G	4C1	B	4	COE
4C1H	4C1	B	4	COE
4C1I	4C1	B	4	COE
4C1Z	4C1	B	4	COE
4C2A	4C2	B	4	COE
4C2B	4C2	B	4	COE
4C2C	4C2	B	4	COE
4C2D	4C2	B	4	COE
4C2E	4C2	B	4	COE
4C2F	4C2	B	4	COE
4C2G	4C2	B	4	COE
4C2H	4C2	B	4	COE
4C2I	4C2	B	4	COE
4C2Z	4C2	B	4	COE
4C3A	4C3	B	4	COE
4C3B	4C3	B	4	COE
4C3C	4C3	B	4	COE
4C3D	4C3	B	4	COE
4C3E	4C3	B	4	COE
4C3F	4C3	B	4	COE
4C3G	4C3	B	4	COE
4C3H	4C3	B	4	COE
4C3I	4C3	B	4	COE
4C3Z	4C3	B	4	COE
4C4A	4C4	B	4	COE
4C4B	4C4	B	4	COE
4C4C	4C4	B	4	COE
4C4D	4C4	B	4	COE
4C4E	4C4	B	4	COE
4C4F	4C4	B	4	COE
4C4G	4C4	B	4	COE
4C4H	4C4	B	4	COE
4Q1A	4Q1	B	4	COPC
4Q1B	4Q1	B	4	COPC
4Q1C	4Q1	B	4	COPC
4Q1D	4Q1	B	4	COPC
4Q1E	4Q1	B	4	COPC
4Q1F	4Q1	B	4	COPC
4Q1G	4Q1	B	4	COPC
4Q1H	4Q1	B	4	COPC
4Q2A	4Q2	B	4	COPC
4Q2B	4Q2	B	4	COPC
4Q2C	4Q2	B	4	COPC
4Q2D	4Q2	B	4	COPC
4Q2E	4Q2	B	4	COPC
4Q2F	4Q2	B	4	COPC
4Q2G	4Q2	B	4	COPC
4Q2H	4Q2	B	4	COPC
\.


--
-- Data for Name: booking_batch; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.booking_batch (booking_id, batch_id) FROM stdin;
\.


--
-- Data for Name: booking_request; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.booking_request (booking_id, faculty_code, classroom_id, booking_date, start_time, end_time, status, reason) FROM stdin;
\.


--
-- Data for Name: classroom; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.classroom (classroom_id, capacity, block) FROM stdin;
H2210	60	H-Block
T102	60	T-Block
W	60	W-Block
T201	60	T-Block
T202	60	T-Block
SHOP	60	SHOP-Block
T203	60	T-Block
T205	60	T-Block
T105	210	T-Block
E304	30	E-Block
E301	60	E-Block
G312	30	G-Block
F312	60	F-Block
CED CAD(CD119)	60	CED-Block
B109	30	B-Block
D115	120	D-Block
LP104	150	LP-Block
E310	60	E-Block
T101	330	T-Block
CAD3	30	Labs & Workshops
MED CAD	30	Labs & Workshops
CED CAD	30	Labs & Workshops
APC-5	240	A-Block
E203	30	E-Block
LT301	250	LT-Block
L209	30	L-Block
L005	60	L-Block
L004	180	L-Block
F314	30	F-Block
MOL BIO	30	M-Block
C218	30	C-Block
E303	30	E-Block
G249	30	G-Block
LP108	180	LP-Block
E314	30	E-Block
C211	120	C-Block
LC28	60	LC-Block
CAD-1 LAB	210	Labs & Workshops
CAD-2 LAB	210	Labs & Workshops
L009	60	L-Block
F208	120	F-Block
E103	300	E-Block
D117	30	D-Block
LC41	60	LC-Block
B119	30	B-Block
BC124	30	B-Block
C203	30	C-Block
F203	120	F-Block
F107	120	F-Block
CAD(D102)	60	CAD-Block
E107	120	E-Block
B311	30	B-Block
CED CAD(CD 119)	60	CED-Block
WORK	60	WORK-Block
APC-4	60	APC-Block
CBTL(G253-A)	60	CBTL-Block
LC24	60	LC-Block
LC25	60	LC-Block
LC40	60	LC-Block
BHL	60	BHL-Block
BPL	60	BPL-Block
SM	60	SM-Block
FM	60	FM-Block
PG(G201)	60	PG-Block
NA2	60	NA-Block
FIST(G307)	60	FIST-Block
F315(C212)	60	F-Block
AUTO(W121)	60	AUTO-Block
HT(W118A)	60	HT-Block
ROS	60	ROS-Block
RT LAB(H219A)	60	RT-Block
IOT(L302)	60	IOT-Block
ML(L009)	60	ML-Block
PSS(H220)	60	PSS-Block
NETWORK(H223)	60	NETWORK-Block
IOT(D206B)	60	IOT-Block
BMC(C323)	60	BMC-Block
LL313	60	LL-Block
---	60	Main
BAJAJ LAB	60	BAJAJ-Block
IA(H214)	60	IA-Block
MET	60	MET-Block
MT(H104)	60	MT-Block
CAM(H107)	60	CAM-Block
PL2(L008)	60	PL-Block
RT(H219A)	60	RT-Block
PL3(L010)	60	PL-Block
S	60	S-Block
ISD(C223)	60	ISD-Block
PE(C113)	60	PE-Block
PGAS-2(L410)	60	PGAS-Block
F11	60	F-Block
IA(214)	60	IA-Block
TFS(C225)	60	TFS-Block
IS-2(L409)	60	IS-Block
GA(L002)	60	GA-Block
?	60	Main
LE101	60	LE-Block
C332	30	C-Block
G123	60	G-Block
G143	60	G-Block
G145	60	G-Block
G319	60	G-Block
G322	60	G-Block
G324	60	G-Block
LT102	500	LT-Block
L007	30	L-Block
T302	30	T-Block
G141	30	G-Block
T106	210	T-Block
D119	30	D-Block
F313	30	F-Block
T303	30	T-Block
L011	30	L-Block
LP105	180	LP-Block
G310	30	G-Block
E312	60	E-Block
G253	30	G-Block
E110	30	E-Block
D101	30	D-Block
D112	30	D-Block
E313	30	E-Block
E308	120	E-Block
APC7	240	A-Block
LT403	150	LT-Block
L201	60	L-Block
L202	60	L-Block
LT303	250	LT-Block
G309	30	G-Block
G201	30	G-Block
LT302	250	LT-Block
G307	60	G-Block
LT401	210	LT-Block
C324	30	C-Block
MICRO	30	M-Block
BIOPROCESS	60	B-Block
F104	90	F-Block
H108	60	H-Block
LP109	90	LP-Block
W123	60	W-Block
G203	30	G-Block
B118	30	B-Block
B112	30	B-Block
G321	30	G-Block
L104	30	L-Block
E101	300	E-Block
F110	90	F-Block
E205	210	E-Block
L501	30	L-Block
F209	210	F-Block
F201	90	F-Block
F301	60	F-Block
B107	30	B-Block
B211	30	B-Block
C217	30	C-Block
C117	30	C-Block
C327	60	C-Block
B213	60	B-Block
BC125	30	B-Block
E102	120	E-Block
C120	30	C-Block
B124	30	B-Block
E204	30	E-Block
E104	330	E-Block
L106	270	L-Block
B309	210	B-Block
B208	150	B-Block
D207	30	D-Block
C220	30	C-Block
VL301	30	Venture Lab
C102	30	C-Block
C303	30	C-Block
D202	30	D-Block
D201	30	D-Block
F108	120	F-Block
L010	90	L-Block
E305	30	E-Block
C309	30	C-Block
B223	30	B-Block
E306	60	E-Block
E106	90	E-Block
LP103	150	LP-Block
L003	60	L-Block
F310	60	F-Block
LP101	240	LP-Block
F306	30	F-Block
LP102	150	LP-Block
F311	30	F-Block
CAD-1	120	Labs & Workshops
LT402	150	LT-Block
F315	30	F-Block
L107	30	L-Block
B301	150	B-Block
BIO PROCESS	30	B-Block
BIO PROCEES	30	B-Block
B307	180	B-Block
D122	60	D-Block
L208	150	L-Block
F206	180	F-Block
F303	90	F-Block
B209	180	B-Block
C325	30	C-Block
D116	120	D-Block
B304	150	B-Block
C334	30	C-Block
F103	210	F-Block
G303	30	G-Block
F210	90	F-Block
CAD-2	30	Labs & Workshops
F302	60	F-Block
L302	30	L-Block
C221	120	C-Block
F316	90	F-Block
F204	90	F-Block
RT LAB(H21	60	H-Block
H106	60	H-Block
F207	180	F-Block
B203	60	B-Block
E105	30	E-Block
F101	60	F-Block
F105	60	F-Block
F106	60	F-Block
F112	60	F-Block
F205	60	F-Block
F211	60	F-Block
F212	60	F-Block
F305	60	F-Block
F307	60	F-Block
F308	60	F-Block
STEP	30	Main
W118A	60	W-Block
B105	30	B-Block
E311	30	E-Block
L008	90	L-Block
G253A	30	G-Block
C201	30	C-Block
LT101	500	LT-Block
LT103	500	LT-Block
H221	60	H-Block
H222	30	H-Block
G114	30	G-Block
G325	60	G-Block
G317	30	G-Block
E108	180	E-Block
L401	150	L-Block
CBTL	30	C-Block
CBCL	30	C-Block
LAB	120	Labs & Workshops
APC8	150	A-Block
L102	30	L-Block
D102	60	D-Block
MED	30	Labs & Workshops
G204	30	G-Block
L206	240	L-Block
C212	30	C-Block
E307	90	E-Block
B303	180	B-Block
E302	60	E-Block
L430	150	L-Block
L301	60	L-Block
L409	120	L-Block
B204	30	B-Block
MAL-RA	150	M-Block
C202	180	C-Block
F109	90	F-Block
ACTIVITY SPACE 2	210	A-Block
H220	150	H-Block
B216	30	B-Block
D206B	60	D-Block
C328	60	C-Block
W121	120	W-Block
B305	240	B-Block
C326	240	C-Block
B302	240	B-Block
F102	210	F-Block
CAM	30	Labs & Workshops
L105	30	L-Block
C323	150	C-Block
F304	30	F-Block
F309	60	F-Block
H107	30	H-Block
L410	90	L-Block
L408	30	L-Block
L402	240	L-Block
B106	120	B-Block
L002	30	L-Block
L313	30	L-Block
L308	30	L-Block
L429	150	L-Block
B214	30	B-Block
C210	60	C-Block
C333	120	C-Block
C113	120	C-Block
C223	30	C-Block
B308	120	B-Block
CSED	180	C-Block
CSDE	90	C-Block
BAJAJ	30	Labs & Workshops
CSED ROOM	90	C-Block
L312	30	L-Block
WORKSHOP	30	Labs & Workshops
H223	30	H-Block
L103	30	L-Block
L307	60	L-Block
E202	30	E-Block
L207	150	L-Block
F111	30	F-Block
F202	90	F-Block
L101	30	L-Block
BSL	210	B-Block
C225	30	C-Block
H219A	90	H-Block
H214	90	H-Block
LP106	250	LP-Block
\.


--
-- Data for Name: classroom_unassigned; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.classroom_unassigned (classroom_id, capacity, block, removed_at, reason) FROM stdin;
B113	60	B-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
B212	60	B-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
C101	60	C-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
C122	60	C-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
C205	60	C-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
C214	60	C-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
D206	60	D-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
D218	60	D-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
E109	60	E-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
E201	60	E-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
E206	60	E-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
E207	60	E-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
E208	60	E-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
E209	60	E-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
E210	60	E-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
E211	60	E-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
F101	60	F-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
F105	60	F-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
F106	60	F-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
F112	60	F-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
F205	60	F-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
F211	60	F-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
F212	60	F-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
F305	60	F-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
F307	60	F-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
F308	60	F-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
H104	60	H-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
H203	60	H-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
H204	60	H-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
H205	60	H-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
H206	60	H-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
H218	60	H-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
LP107	60	LP-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
LP110	60	LP-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
W118A	60	W-Block	2026-11-06 22:24:04.498595	Temporarily removed: No classes scheduled in master combined timetable
\.


--
-- Data for Name: course; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.course (course_id, course_name, lecture_hrs, tutorial_hrs, practical_hrs, credits, department) FROM stdin;
UPH010	UPH010	\N	\N	\N	\N	Academic
UEE002	PRINCIPLES OF ELECTRICAL ENGINEERING	3	0	2	4.0	COBS
SKS	SKS	\N	\N	\N	\N	Academic
RTK	RTK	\N	\N	\N	\N	Academic
SN	SN	\N	\N	\N	\N	Academic
MA023	MA023	\N	\N	\N	\N	Academic
ROK	ROK	\N	\N	\N	\N	Academic
VG	VG	\N	\N	\N	\N	Academic
MND	MND	\N	\N	\N	\N	Academic
AG	AG	\N	\N	\N	\N	Academic
SCS	SCS	\N	\N	\N	\N	Academic
RBD	RBD	\N	\N	\N	\N	Academic
VS	VS	\N	\N	\N	\N	Academic
VVK/AP	VVK/AP	\N	\N	\N	\N	Academic
SA	SA	\N	\N	\N	\N	Academic
SBJ	SBJ	\N	\N	\N	\N	Academic
APC-5	APC-5	\N	\N	\N	\N	Academic
APC-1	APC-1	\N	\N	\N	\N	Academic
RSF1	RSF1	\N	\N	\N	\N	Academic
PTK/AP	PTK/AP	\N	\N	\N	\N	Academic
RSF2	RSF2	\N	\N	\N	\N	Academic
APS	APS	\N	\N	\N	\N	Academic
UCS303	Operating System	3	0	2	4.0	COPC
UAI302	UAI302	\N	\N	\N	\N	Academic
UAI301	Object Oriented Programming	3	0	2	4.0	AIML
UMA021	Numerical Linear Algebra	3	0	2	4.0	COPC
ALTERN	ALTERN	\N	\N	\N	\N	Academic
UCS301	Data Structures	3	0	2	4.0	COPC
UTA016	ENGINEERING DESIGN PROJECT- 1 (2 SELF EFFORT HOURS)	1	0	2	3.0	EVD
UBM003	UBM003	\N	\N	\N	\N	Academic
UBM008	UBM008	\N	\N	\N	\N	Academic
UCS321	AI FOR ENGINEERS	2	0	2	3.0	EVD
KKG	KKG	\N	\N	\N	\N	Academic
NK	NK	\N	\N	\N	\N	Academic
UMA017	UMA017	\N	\N	\N	\N	Academic
UBM031	UBM031	\N	\N	\N	\N	Academic
UBM017	UBM017	\N	\N	\N	\N	Academic
UBM009	UBM009	\N	\N	\N	\N	Academic
UBM024	UBM024	\N	\N	\N	\N	Academic
UCH301	UCH301	\N	\N	\N	\N	Academic
UBT310	UBT310	\N	\N	\N	\N	Academic
UBT308	UBT308	\N	\N	\N	\N	Academic
UBT309	UBT309	\N	\N	\N	\N	Academic
UBT307	UBT307	\N	\N	\N	\N	Academic
APC5	APC5	\N	\N	\N	\N	Academic
UTD003	APTITUDE SKILLS BUILDING	2	0	0	2.0	EVD
SSS	SSS	\N	\N	\N	\N	Academic
UBT311	UBT311	\N	\N	\N	\N	Academic
UBT321	UBT321	\N	\N	\N	\N	Academic
AKU	AKU	\N	\N	\N	\N	Academic
ABK	ABK	\N	\N	\N	\N	Academic
UCC306	UCC306	\N	\N	\N	\N	Academic
UCE306	UCE306	\N	\N	\N	\N	Academic
UCC302	UCC302	\N	\N	\N	\N	Academic
UMA303	UMA303	\N	\N	\N	\N	Academic
UCC305	UCC305	\N	\N	\N	\N	Academic
LAB(W1	LAB(W1	\N	\N	\N	\N	Academic
UCH307	UCH307	\N	\N	\N	\N	Academic
UCH302	UCH302	\N	\N	\N	\N	Academic
UCH306	UCH306	\N	\N	\N	\N	Academic
UES012	ENGINEERING MATERIALS	3	1	2	4.5	ECE
UCH409	UCH409	\N	\N	\N	\N	Academic
ASK	ASK	\N	\N	\N	\N	Academic
UCE308	UCE308	\N	\N	\N	\N	Academic
UCE312	UCE312	\N	\N	\N	\N	Academic
UCE310	UCE310	\N	\N	\N	\N	Academic
UMA035	OPTIMIZATION TECHNIQUES	3	0	2	4.0	EVD
UHUXX2	UHUXX2	\N	\N	\N	\N	Academic
RR	RR	\N	\N	\N	\N	Academic
UCT203	DATA STRUCTURES & ALGORITHMS	3	0	2	4.0	COBS
UCTXX3	UCTXX3	\N	\N	\N	\N	Academic
UCT301	UCT301	\N	\N	\N	\N	Academic
UCTXX2	UCTXX2	\N	\N	\N	\N	Academic
UCTXX1	UCTXX1	\N	\N	\N	\N	Academic
UXTXX2	UXTXX2	\N	\N	\N	\N	Academic
UHU012	UHU012	\N	\N	\N	\N	Academic
SPK	SPK	\N	\N	\N	\N	Academic
UTA018	Object Oriented Programming	3	0	2	4.0	COPC
UCS405	Discrete Mathematical Structures	0	0	0	3.0	COE
UCS668	UCS668	\N	\N	\N	\N	Academic
FIRSTW	FIRSTW	\N	\N	\N	\N	Academic
UCS320	Introduction to Sustainable Green Computing	0	0	0	15.0	COE
LAV	LAV	\N	\N	\N	\N	Academic
UES017	UES017	\N	\N	\N	\N	Academic
UCS510	COMPUTER ARCHITECTURE AND ORGANIZATION	0	0	0	3.0	COE
UTA036	UTA036	\N	\N	\N	\N	Academic
UES009	UES009	\N	\N	\N	\N	Academic
UHU050	Evolutionary Psychology	1	0	0	1.0	AIML
UEC612	DIGITAL SYSTEM DESIGN	3	1	2	4.5	EVD
UEC311	CIRCUIT ANALYSIS AND SYNTHESIS	2	1	0	2.5	ECE
VK	VK	\N	\N	\N	\N	Academic
ULC301	ULC301	\N	\N	\N	\N	Academic
UES301	UES301	\N	\N	\N	\N	Academic
ULC302	ULC302	\N	\N	\N	\N	Academic
UMA301	UMA301	\N	\N	\N	\N	Academic
ULC303	ULC303	\N	\N	\N	\N	Academic
UTA030	UTA030	\N	\N	\N	\N	Academic
UES034	UES034	\N	\N	\N	\N	Academic
UEI408	UEI408	\N	\N	\N	\N	Academic
UEI301	UEI301	\N	\N	\N	\N	Academic
UMA302	UMA302	\N	\N	\N	\N	Academic
UEE301	UEE301	\N	\N	\N	\N	Academic
UMA032	UMA032	\N	\N	\N	\N	Academic
UES302	UES302	\N	\N	\N	\N	Academic
UMA028	UMA028	\N	\N	\N	\N	Academic
UEE307	UEE307	\N	\N	\N	\N	Academic
UEC307	UEC307	\N	\N	\N	\N	Academic
UNC302	OBJECT ORIENTED PROGRAMMING	3	0	2	4.0	ENC
UEC304	ELECTRONICS DEVICES AND CIRCUITS	3	1	2	4.5	ENC
UNC305	DISCRETE MATHEMATICS	3	1	0	3.5	ENC
UNC401	DATA STRUCTURES	3	0	2	4.0	ENC
UNC501	OPERATING SYSTEMS	3	0	2	4.0	ENC
UEC302	UEC302	\N	\N	\N	\N	Academic
UVD302	UVD302	\N	\N	\N	\N	Academic
UVD301	UVD301	\N	\N	\N	\N	Academic
MKA	MKA	\N	\N	\N	\N	Academic
UCE	UCE	\N	\N	\N	\N	Academic
BEST-E	BEST-E	\N	\N	\N	\N	Academic
BEST3.	BEST3.	\N	\N	\N	\N	Academic
UMA034	UMA034	\N	\N	\N	\N	Academic
BEST-S	BEST-S	\N	\N	\N	\N	Academic
UMT306	UMT306	\N	\N	\N	\N	Academic
BEST	BEST	\N	\N	\N	\N	Academic
UME309	UME309	\N	\N	\N	\N	Academic
UME517	UME517	\N	\N	\N	\N	Academic
PN/RF1	PN/RF1	\N	\N	\N	\N	Academic
JY	JY	\N	\N	\N	\N	Academic
UMA401	Probability and Statistics	3	0	2	4.0	COPC
UMT404	UMT404	\N	\N	\N	\N	Academic
URA302	URA302	\N	\N	\N	\N	Academic
URAXXX	URAXXX	\N	\N	\N	\N	Academic
BESTEE	BESTEE	\N	\N	\N	\N	Academic
UAI502	UAI502	\N	\N	\N	\N	Academic
UAI501	Image Processing	3	0	2	4.0	AIML
UAI504	Computer Networks	2	0	2	3.0	AIML
CS101	Introduction to Computer Science	\N	\N	\N	\N	First Year
UAI101	UAI101	\N	\N	\N	\N	Academic
APC1	APC1	\N	\N	\N	\N	Academic
UBM001	UBM001	\N	\N	\N	\N	Academic
UCS503	SOFTWARE ENGINEERING	3	0	2	4.0	COPC
UAI503	UAI503	\N	\N	\N	\N	Academic
UCS531	CLOUD COMPUTING	2	0	2	3.0	COPC
UCS539	FINANCE, ACCOUNTING AND VALUATION	2	0	2	3.0	COPC
UCS551	UCS551	\N	\N	\N	\N	Academic
JS	JS	\N	\N	\N	\N	Academic
UCI502	UCI502	\N	\N	\N	\N	Academic
UBM505	UBM505	\N	\N	\N	\N	Academic
UEI614	UEI614	\N	\N	\N	\N	Academic
UBM605	UBM605	\N	\N	\N	\N	Academic
UEI831	UEI831	\N	\N	\N	\N	Academic
UBM504	UBM504	\N	\N	\N	\N	Academic
UBT514	UBT514	\N	\N	\N	\N	Academic
UBT517	UBT517	\N	\N	\N	\N	Academic
UBT512	UBT512	\N	\N	\N	\N	Academic
UBT518	UBT518	\N	\N	\N	\N	Academic
FIRSTF	FIRSTF	\N	\N	\N	\N	Academic
N	N	\N	\N	\N	\N	Academic
VKH	VKH	\N	\N	\N	\N	Academic
UBT521	UBT521	\N	\N	\N	\N	Academic
UBT513	UBT513	\N	\N	\N	\N	Academic
UBT516	UBT516	\N	\N	\N	\N	Academic
UTA025	INNOV ATION AND ENTREPRENEURSHIP	0	0	0	3.0	COE
RM	RM	\N	\N	\N	\N	Academic
UBT515	UBT515	\N	\N	\N	\N	Academic
PKH	PKH	\N	\N	\N	\N	Academic
APH	APH	\N	\N	\N	\N	Academic
UCC504	UCC504	\N	\N	\N	\N	Academic
UCC503	UCC503	\N	\N	\N	\N	Academic
LC23	LC23	\N	\N	\N	\N	Academic
UCC505	UCC505	\N	\N	\N	\N	Academic
UCC521	UCC521	\N	\N	\N	\N	Academic
UCC502	UCC502	\N	\N	\N	\N	Academic
UCE693	UCE693	\N	\N	\N	\N	Academic
LAB2	LAB2	\N	\N	\N	\N	Academic
UCC501	UCC501	\N	\N	\N	\N	Academic
UC501	UC501	\N	\N	\N	\N	Academic
UCH405	UCH405	\N	\N	\N	\N	Academic
UCH501	UCH501	\N	\N	\N	\N	Academic
UCH506	UCH506	\N	\N	\N	\N	Academic
UCH509	UCH509	\N	\N	\N	\N	Academic
UCH401	UCH401	\N	\N	\N	\N	Academic
MDS	MDS	\N	\N	\N	\N	Academic
AC	AC	\N	\N	\N	\N	Academic
UCE501	UCE501	\N	\N	\N	\N	Academic
UCE513	UCE513	\N	\N	\N	\N	Academic
UCE512	UCE512	\N	\N	\N	\N	Academic
HS	HS	\N	\N	\N	\N	Academic
UCE521	UCE521	\N	\N	\N	\N	Academic
UCE511	UCE511	\N	\N	\N	\N	Academic
UCE401	UCE401	\N	\N	\N	\N	Academic
VVK	VVK	\N	\N	\N	\N	Academic
UCT512	UCT512	\N	\N	\N	\N	Academic
UHU030	BUSINESS STRATEGY	2	0	0	2.0	COBS
UCT513	MACHINE LEARNING	2	1	2	3.5	COBS
UCT501	UCT501	\N	\N	\N	\N	Academic
UCT502	COMPILER DESIGN	3	0	2	4.0	COBS
UHU042	UHU042	\N	\N	\N	\N	Academic
UHU028	INDUSTRIAL PSYCHOLOGY	3	0	2	4.0	COBS
GK	GK	\N	\N	\N	\N	Academic
M	M	\N	\N	\N	\N	Academic
UHU026	BEHAVIOURAL ECONOMICS	3	0	2	4.0	COBS
UCS615	IMAGE PROCESSING	0	0	0	3.0	COE
UCS553	UCS553	\N	\N	\N	\N	Academic
LC28	LC28	\N	\N	\N	\N	Academic
UCS421	ETHICS AND RISK MITIGATION IN AI	3	0	0	3.0	ENC
UCS534	COMPUTER & NETWORK SECURITY	2	0	2	3.0	COPC
UML501	MACHINE LEARNING	3	0	2	4.0	COPC
UCS532	COMPUTER VISION	2	0	2	3.0	COPC
UMC513	UMC513	\N	\N	\N	\N	Academic
UCS537	SOURCE CODE MANAGEMENT	2	0	2	3.0	COPC
USC503	USC503	\N	\N	\N	\N	Academic
UCS420	Cognitive Computing	2	0	2	3.0	COPC
UCS002	INTRODUCTION TO CYBER SECURITY	2	0	0	2.0	EVD
UHU018	INTRODUCTION TO CORPORATE FINANCE	2	0	0	2.0	EVD
UCS542	UI & UX SPECIALIST	2	0	2	3.0	COPC
LAB12	LAB12	\N	\N	\N	\N	Academic
UEC750	MOS CIRCUIT DESIGN	3	1	2	4.5	ECE
UEC519	UEC519	\N	\N	\N	\N	Academic
UEC512	UEC512	\N	\N	\N	\N	Academic
UEC502	UEC502	\N	\N	\N	\N	Academic
UEC513	EMBEDDED SYSTEMS	3	0	2	4.0	EVD
PK	PK	\N	\N	\N	\N	Academic
UEC521	DESIGN USING SYSTEM VERILOG	2	0	2	3.0	ECE
UEC520	MACHINE LEARNING	2	0	2	3.0	ECE
UEC523	UEC523	\N	\N	\N	\N	Academic
SMD	SMD	\N	\N	\N	\N	Academic
NS	NS	\N	\N	\N	\N	Academic
NJ	NJ	\N	\N	\N	\N	Academic
SCB	SCB	\N	\N	\N	\N	Academic
ULC501	ULC501	\N	\N	\N	\N	Academic
UEE512	UEE512	\N	\N	\N	\N	Academic
UEE508	UEE508	\N	\N	\N	\N	Academic
ULC512	ULC512	\N	\N	\N	\N	Academic
ULC601	ULC601	\N	\N	\N	\N	Academic
ULC502	ULC502	\N	\N	\N	\N	Academic
ULC513	ULC513	\N	\N	\N	\N	Academic
UEI306	UEI306	\N	\N	\N	\N	Academic
UEIXXX	UEIXXX	\N	\N	\N	\N	Academic
UEI601	UEI601	\N	\N	\N	\N	Academic
UEI608	UEI608	\N	\N	\N	\N	Academic
UEI604	UEI604	\N	\N	\N	\N	Academic
UEE510	UEE510	\N	\N	\N	\N	Academic
UEE504	UEE504	\N	\N	\N	\N	Academic
UEE410	UEE410	\N	\N	\N	\N	Academic
UEE514	UEE514	\N	\N	\N	\N	Academic
UEI501	UEI501	\N	\N	\N	\N	Academic
UEE451	UEE451	\N	\N	\N	\N	Academic
UEI510	UEI510	\N	\N	\N	\N	Academic
UNC503	UNC503	\N	\N	\N	\N	Academic
UEC310	UEC310	\N	\N	\N	\N	Academic
UEC716	DATABASE MANAGEMENT SYSTEMS	3	0	2	4.0	ENC
AB	AB	\N	\N	\N	\N	Academic
ANK	ANK	\N	\N	\N	\N	Academic
UNC514	DATA SCIENCE FUNDAMENTALS	2	0	2	3.0	ENC
UNC502	UNC502	\N	\N	\N	\N	Academic
UNC301	UNC301	\N	\N	\N	\N	Academic
GPK	GPK	\N	\N	\N	\N	Academic
UVD501	UVD501	\N	\N	\N	\N	Academic
UEC867	MODERN CONTROL THEORY	2	1	0	2.5	ECE
UEC610	COMPUTER ARCHITECTURE	3	0	0	3.0	ECE
UVD515	HARDWARE MODELING USING VERILOG	2	0	2	3.0	EVD
VVG	VVG	\N	\N	\N	\N	Academic
UTA024	Engineering Design Project II	0	0	0	15.0	COE
UMT403	UMT403	\N	\N	\N	\N	Academic
UMT503	UMT503	\N	\N	\N	\N	Academic
UMT504	UMT504	\N	\N	\N	\N	Academic
UMT521	UMT521	\N	\N	\N	\N	Academic
DMG/SP	DMG/SP	\N	\N	\N	\N	Academic
UME403	UME403	\N	\N	\N	\N	Academic
UME511	UME511	\N	\N	\N	\N	Academic
UME725	UME725	\N	\N	\N	\N	Academic
AKM	AKM	\N	\N	\N	\N	Academic
LAB (C	LAB (C	\N	\N	\N	\N	First Year
APC-4	APC-4	\N	\N	\N	\N	First Year
HP	HP	\N	\N	\N	\N	First Year
H	H	\N	\N	\N	\N	First Year
UEN008	ENERGY AND ENVIRONMENT	2	0	0	2.0	ECE
UMT802	UMT802	\N	\N	\N	\N	Academic
URA521	URA521	\N	\N	\N	\N	Academic
DMC	DMC	\N	\N	\N	\N	Academic
UME501	UME501	\N	\N	\N	\N	Academic
SPP/RS	SPP/RS	\N	\N	\N	\N	Academic
UME720	UME720	\N	\N	\N	\N	Academic
UME404	UME404	\N	\N	\N	\N	Academic
UME718	UME718	\N	\N	\N	\N	Academic
UME633	UME633	\N	\N	\N	\N	Academic
RSJ/SP	RSJ/SP	\N	\N	\N	\N	Academic
UME408	UME408	\N	\N	\N	\N	Academic
ABY	ABY	\N	\N	\N	\N	Academic
UME411	UME411	\N	\N	\N	\N	Academic
AM/SPP	AM/SPP	\N	\N	\N	\N	Academic
NF	NF	\N	\N	\N	\N	Academic
BJS	BJS	\N	\N	\N	\N	Academic
RKG	RKG	\N	\N	\N	\N	Academic
UBM603	UBM603	\N	\N	\N	\N	Academic
UBM701	UBM701	\N	\N	\N	\N	Academic
UBM706	UBM706	\N	\N	\N	\N	Academic
UBM702	UBM702	\N	\N	\N	\N	Academic
AVS	AVS	\N	\N	\N	\N	Academic
UBT837	UBT837	\N	\N	\N	\N	Academic
UBT844	UBT844	\N	\N	\N	\N	Academic
UEI744	UEI744	\N	\N	\N	\N	Academic
UTD004	CAMPUS 2 CORPORATE	2	0	0	2.0	EVD
UEI712	UEI712	\N	\N	\N	\N	Academic
UMA601	UMA601	\N	\N	\N	\N	Academic
UEE744	UEE744	\N	\N	\N	\N	Academic
UEC823	SOFT COMPUTING	2	0	2	3.0	ENC
UEC642	UEC642	\N	\N	\N	\N	Academic
UEC735	BIG DATA ANALYTICS	2	0	2	3.0	ENC
UEC640	IOT BASED SYSTEMS	2	0	2	3.0	ECE
UEC634	CLOUD COMPUTING TECHNOLOGY	2	0	2	3.0	EVD
UVD701	CAD FOR VLSI	2	0	2	3.0	EVD
UVD714	UVD714	\N	\N	\N	\N	Academic
UME722	UME722	\N	\N	\N	\N	Academic
UME708	UME708	\N	\N	\N	\N	Academic
URA753	URA753	\N	\N	\N	\N	Academic
UME715	UME715	\N	\N	\N	\N	Academic
ASO	ASO	\N	\N	\N	\N	Academic
URA731	URA731	\N	\N	\N	\N	Academic
URA745	URA745	\N	\N	\N	\N	Academic
UEE703	UEE703	\N	\N	\N	\N	Academic
URA751	URA751	\N	\N	\N	\N	Academic
CAPSTO	CAPSTO	\N	\N	\N	\N	Academic
UCS671	UCS671	\N	\N	\N	\N	Academic
UEE708	UEE708	\N	\N	\N	\N	Academic
URA701	URA701	\N	\N	\N	\N	Academic
UME752	UME752	\N	\N	\N	\N	Academic
DMG	DMG	\N	\N	\N	\N	Academic
UME742	UME742	\N	\N	\N	\N	Academic
URA741	URA741	\N	\N	\N	\N	Academic
UME730	UME730	\N	\N	\N	\N	Academic
UME754	UME754	\N	\N	\N	\N	Academic
UME741	UME741	\N	\N	\N	\N	Academic
UCS701	Artificial Intelligence Project	3	1	0	3.5	COPC
LAB (W	LAB (W	\N	\N	\N	\N	First Year
HP L	HP L	\N	\N	\N	\N	First Year
BEST E	BEST E	\N	\N	\N	\N	First Year
BEST P	BEST P	\N	\N	\N	\N	First Year
UEE527	UEE527	\N	\N	\N	\N	First Year
UEC518	UEC518	\N	\N	\N	\N	First Year
UME744	UME744	\N	\N	\N	\N	First Year
UME751	UME751	\N	\N	\N	\N	First Year
UME743	UME743	\N	\N	\N	\N	First Year
UEI743	UEI743	\N	\N	\N	\N	First Year
URA413	URA413	\N	\N	\N	\N	First Year
RF4	RF4	\N	\N	\N	\N	Academic
UEI733	UEI733	\N	\N	\N	\N	First Year
UEE601	UEE601	\N	\N	\N	\N	First Year
-	-	\N	\N	\N	\N	First Year
?	?	\N	\N	\N	\N	First Year
LA2	LA2	\N	\N	\N	\N	Academic
G325	G325	\N	\N	\N	\N	Academic
UCS673	ETHICAL HACKING-1	2	0	2	3.0	COPC
UMC632	FINANCIAL MATHEMATICS	0	0	0	3.0	COE
UMA071	OPTIMIZATION TECHNIQUES	3	0	2	4.0	COPC
UCS635	GPU COMPUTING	2	0	2	3.0	COPC
UCS659	BUILD AND RELEASE MANAGEMENT	2	0	2	3.0	COPC
UCS645	PARALLEL & DISTRIBUTED COMPUTING	2	0	2	3.0	COPC
UCS648	CYBER FORENSICS	2	0	2	3.0	COPC
UCS661	DATABASE ENGINEER	2	0	2	3.0	COPC
UCS662	TEST AUTOMATION	2	0	2	3.0	COPC
UCS674	ETHICAL HACKING-II	2	0	2	3.0	COPC
UMC633	MATHEMATICS FOR QUANTUM COMPUTING	2	0	2	3.0	COPC
UCS550	NETWORK DEFENCE	2	0	2	3.0	COPC
UCS679	DATA ANALYTICS IN AUTOMOBILE ENGINEERING	3	0	0	3.0	COPC
UCS636	3D MODELLING AND ANIMATION	2	0	2	3.0	COPC
UCS638	SECURE CODING	2	0	2	3.0	COPC
UES013	Electrical & Electronics Engineering	0	0	0	3.0	COE
UES103	PROGRAMMING FOR PROBLEM SOLVING	3	0	2	4.0	ENC
UES101	ENGINEERING DRAWING	2	4	0	4.0	EVD
UCS101	Test Class	\N	\N	\N	\N	First Year
UPH064	NANO SCIENCE AND NANO- MATERIALS	2	0	0	2.0	EVD
UEN006	TECHNOLOGIES FOR SUSTAINABLE DEVELOPMENT	2	0	0	2.0	EVD
UMA069	GRAPH THEORY AND APPLICATIONS	2	0	0	2.0	EVD
UBT510	BIOLOGY FOR ENGINEERS	2	0	0	2.0	EVD
UMA070	ADVANCED NUMERICAL METHODS	2	0	0	2.0	EVD
UHU051	CREATIVE WRITING	2	0	0	2.0	EVD
UCS617	MICROPROCESSOR-BASED SYSTEMS DESIGN	0	0	0	3.0	COE
UMA004	Mathematics-II	3	1	0	3.5	AIML
UAI402	Data Engineering	3	0	2	4.0	AIML
UCT201	LINEAR ALGEBRA	3	1	0	3.5	COBS
UCT202	STATISTICAL MODELING	3	0	2	4.0	COBS
UEC002	PRINCIPLES OF ELECTRONICS	3	0	2	4.0	COBS
UHU007	FUNDAMENTALS OF ECONOMICS	2	0	0	2.0	COBS
UEN003	ENVIRONMENTAL STUDIES	2	0	0	2.0	COBS
UCT303	OBJECT ORIENTED PROGRAMMING	3	0	2	4.0	COBS
UCT304	COMPUTATIONAL STATISTICS	3	1	2	4.5	COBS
UCT305	SOFTWARE ENGINEERING	3	0	2	4.0	COBS
UCT401	OPERATING SYSTEMS	3	0	2	4.0	COBS
UCT402	DATABASE MANAGEMENT SYSTEMS	3	0	2	4.0	COBS
UCT403	SOFTWARE DESIGN WITH UML	2	0	2	3.0	COBS
UHU024	DESIGN THINKING	2	0	2	3.0	COBS
UMA019	OPERATIONS RESEARCH	3	0	2	4.0	COBS
UHU029	FUNDAMENTALS OF MANAGEMENT	2	0	0	2.0	COBS
UCT601	COMPUTER NETWORKS	3	0	2	4.0	COBS
UCT602	INFORMATION SECURITY	3	0	2	4.0	COBS
UCT603	ARTIFICIAL INTELLIGENCE	3	0	2	4.0	COBS
UHU043	FINANCIAL & COST ACCOUNTING	2	0	0	2.0	COBS
UCT801	ETHICAL HACKING	3	0	2	4.0	COBS
UCT511	CONVERSATIONAL SYSTEMS	2	1	2	3.5	COBS
UCT631	ROBOTICS AND EMBEDDED SYSTEMS	3	0	2	4.0	COBS
UCT632	MODERN WEB APPLICATIONS	3	0	2	4.0	COBS
UCT633	DATA MINING & ANALYTICS	3	0	2	4.0	COBS
UCT642	ENTERPRISE SYSTEMS	2	0	2	3.0	COBS
UHU046	ADVANCE FINANCE	2	0	2	3.0	COBS
UCT722	INTRODUCTION TO IOT	2	1	2	3.5	COBS
UCT733	MOBILE COMPUTING	2	0	2	3.0	COBS
UHU052	The Evolutionary Basis of Human Behaviour for Engineers	0	0	0	3.0	COE
UCS415	Design and Analysis of Algorithms	0	0	0	3.0	COE
UCS310	Database Management Systems	0	0	0	3.0	COE
UCS414	Computer Networks	3	0	2	4.0	COPC
UCS704	EMBEDDED SYSTEMS DESIGN	0	0	0	3.0	COE
UCS794	CAPSTONE PROJECT	0	0	0	3.0	COE
UCS813	SOCIAL NETWORK ANALYSIS	2	0	2	3.0	COPC
UCS806	ETHICAL HACKING	3	0	2	4.0	COPC
UCS890	CAPSTONE PROJECT II	0	0	0	3.0	COE
UCS619	QUANTUM COMPUTING	3	0	2	4.0	COPC
UCS714	Agentic AI	2	0	2	3.0	COPC
UCS797	CAPSTONE PROJECT	0	0	2	8.0	COPC
UMC744	CRYPTOGRAPHY AND CODING THEORY	2	0	2	3.0	COPC
UCS754	BLOCKCHAIN TECHNOLOGY AND APPLICATIONS	2	0	2	3.0	COPC
UMC512	MATHEMATICAL MODELING AND SIMULATION	0	0	0	3.0	COE
UMC622	MATRIX COMPUTATION	2	0	2	3.0	COPC
UMC742	COMPUTATIONAL NUMBER THEORY	0	0	0	3.0	COE
UCS548	FOUNDATION OF DATA SCIENCE	2	0	2	3.0	COPC
UCS654	PREDICTIVE ANALYTICS USING STATISTICS	2	0	2	3.0	COPC
UCS761	DEEP LEARNING	2	0	2	3.0	COPC
UCS675	FINANCIAL MARKETS AND PORTFOLIO THEORY	2	0	2	3.0	COPC
UCS658	DERIVATIVES PRICING, TRADING AND STRATEGIES	2	0	2	3.0	COPC
UCS660	CONTINUOUS INTEGRATION AND CONTINUOUS DEPLOYMENT	2	0	2	3.0	COPC
UCS678	INTELLIGENT TRANSPORTATION SYSTEMS	3	0	0	3.0	COPC
UCS762	CYBER SECURITY FOR MOBILITY SYSTEMS	3	0	0	3.0	COPC
UHU017	INTRODUCTION TO COGNITIVE SCIENCE	2	0	0	2.0	EVD
UNC512	AUGMENTED AND VIRTUAL REALITY	2	0	2	3.0	ENC
UEC714	FIBER OPTIC COMMUNICATION	2	0	2	3.0	ECE
UNC513	SOFTWARE ENGINEERING	2	0	2	3.0	ENC
UEC631	5G WIRELESS COMMUNICATION	3	0	0	3.0	ENC
UCS760	UCS760	\N	\N	\N	\N	Academic
UEC635	BLOCKCHAIN TECHNOLOGY	2	0	2	3.0	ENC
UEC734	COMPILER CONSTRUCTION	3	0	0	3.0	ENC
UEC638	VLSI TESTING AND VERIFICATION	2	0	2	3.0	ECE
UTD002	EMPLOYABILITY DEVELOPMENT SKILL	2	0	0	2.0	ENC
UNC402	DATA STRUCTURES	3	0	2	4.0	ECE
UEC404	SIGNALS AND SYSTEMS	3	1	2	4.5	EVD
UEC301	ANALOG ELECTRONIC CIRCUITS	3	1	2	4.5	ECE
UEC797	CAPSTONE PROJECT	0	0	2	8.0	ECE
UNC801	DATA SCIENCE for ENGINEERS	3	0	0	3.0	ECE
UEC897	PROJECT	0	0	0	9.0	ECE
UNC515	OPERATING SYSTEMS	2	0	2	3.0	ECE
UEC522	DATA COMMUNICATION	2	0	2	3.0	ECE
UEC832	RADAR AND REMOTE SENSING	3	0	0	3.0	ECE
UEC643	AUDIO AND VIDEO PROCESSING	2	0	2	3.0	ECE
UEC644	ANALOG IC DESIGN	2	0	2	3.0	ECE
UEC645	MICROWAVE ENGINEERING	2	0	2	3.0	ECE
UEC751	DSP PROCESSORS	3	0	0	3.0	ECE
UEC812	WIRELESS SENSOR NETWORKS	3	0	0	3.0	ECE
UVD602	ANALOG CMOS DESIGN	3	1	2	4.5	EVD
UEC827	ASIC AND FPGA	2	0	2	3.0	EVD
UVD514	DATA STRUCTURES	2	0	2	3.0	EVD
UVD621	SYSTEM VERILOG	2	0	2	3.0	EVD
UVD626	OPERATING SYSTEM	2	0	2	3.0	EVD
UVD632	HIGH SPEED VLSI DESIGN	3	0	0	3.0	EVD
UEC620	DEEP LEARNING FOR COMPUTER VISION	3	0	0	3.0	EVD
UCS772	DATA SCIENCE: COMPUTER VISION & NLP	\N	\N	\N	\N	Computer Science and Engineering
UCS758	SYSTEM PROVISIONING AND CONFIGURATION MANAGEMENT	\N	\N	\N	\N	Computer Science and Engineering
UCS664	CONVERSATIONAL AI: NATURAL LANGUAGE PROCESSING	\N	\N	\N	\N	Computer Science and Engineering
UCS749	CONVERSATIONAL AI: SPEECH PROCESSING & SYNTHESIS	\N	\N	\N	\N	Computer Science and Engineering
UCS547	EDGE AI AND ROBOTICS: ACCELERATED DATA SCIENCE	\N	\N	\N	\N	Computer Science and Engineering
UEC646	NETWORK AND COMMUNICATION FOR CONNECTED VEHICLES	\N	\N	\N	\N	Computer Science and Engineering
UEC647	MODEL BASED SYSTEM DESIGN	\N	\N	\N	\N	Computer Science and Engineering
UME625	ALTERNATIVE FUELS FOR VEHICLES	\N	\N	\N	\N	Computer Science and Engineering
UHU016	INTRODUCTORY COURSE IN FRENCH	\N	\N	\N	\N	Computer Science and Engineering
PCL105	M.E. TRANSPORTATION Ist SEM Course	\N	\N	\N	\N	First Year
PCS206	1ME(CS)1 Course	\N	\N	\N	\N	First Year
MCA207	1MCA 3 Course	\N	\N	\N	\N	First Year
MCA109	1MCA 4 Course	\N	\N	\N	\N	First Year
PYTHON	1ST YEAR Course	\N	\N	\N	\N	First Year
PHY102	G1 Course	\N	\N	\N	\N	First Year
MCA302	1MCA 1 Course	\N	\N	\N	\N	First Year
DD	M.Tech. BTD Course	\N	\N	\N	\N	First Year
MICROL	MS 1(BT2) Course	\N	\N	\N	\N	First Year
MCA102	1MCA 2 Course	\N	\N	\N	\N	First Year
PHY101	G1 Course	\N	\N	\N	\N	First Year
PBT303	MS 2(BT2) Course	\N	\N	\N	\N	First Year
MCA303	2MCA3 Course	\N	\N	\N	\N	First Year
CORELA	MS 1(BT2) Course	\N	\N	\N	\N	First Year
MCA105	1MCA 2 Course	\N	\N	\N	\N	First Year
PCY307	MSC IInd Yr CHEM Course	\N	\N	\N	\N	First Year
MOLBIO	MS 2(BT1) Course	\N	\N	\N	\N	First Year
PVL113	MTECH VLSI Course	\N	\N	\N	\N	First Year
PCE204	M.E. STRUCTURES Ist SEM Course	\N	\N	\N	\N	First Year
PMC	1ST YEAR Course	\N	\N	\N	\N	First Year
PEV106	1ST YEAR(EIED) Course	\N	\N	\N	\N	First Year
PCS111	1ME(CS)1 Course	\N	\N	\N	\N	First Year
G204	M.Tech. 1 (BT) Course	\N	\N	\N	\N	First Year
JM	MSC BTD 1st Year Course	\N	\N	\N	\N	First Year
DSS011	P.H.D Course	\N	\N	\N	\N	First Year
PAI101	1MEAI 1 Course	\N	\N	\N	\N	First Year
OVQ	M.Tech. BTD Course	\N	\N	\N	\N	First Year
PHY104	G1 Course	\N	\N	\N	\N	First Year
PPH301	G1 Course	\N	\N	\N	\N	First Year
PBT301	MS 2(BT1) Course	\N	\N	\N	\N	First Year
MVR	MSC BTD 2nd Year Course	\N	\N	\N	\N	First Year
STEP1S	M.Tech. 1 (BT) Course	\N	\N	\N	\N	First Year
BIOCHE	M.Tech. 1 (BT) Course	\N	\N	\N	\N	First Year
PTE101	M.E. TRANSPORTATION Ist SEM Course	\N	\N	\N	\N	First Year
PPH314	G1 Course	\N	\N	\N	\N	First Year
PEV101	1ST YEAR(EIED) Course	\N	\N	\N	\N	First Year
PCS114	1ME(CS)1 Course	\N	\N	\N	\N	First Year
DMC016	P.H.D Course	\N	\N	\N	\N	First Year
PTE104	M.E. TRANSPORTATION Ist SEM Course	\N	\N	\N	\N	First Year
PBT305	MS 2(BT1) Course	\N	\N	\N	\N	First Year
PEV104	1ST YEAR(EIED) Course	\N	\N	\N	\N	First Year
PBY109	M.Tech. 1 (BT) Course	\N	\N	\N	\N	First Year
PBT114	MS 1(BT2) Course	\N	\N	\N	\N	First Year
PBT304	MS 2(BT1) Course	\N	\N	\N	\N	First Year
LKB	MSc(PHY) 1 Course	\N	\N	\N	\N	First Year
PBT110	MS 1(BT2) Course	\N	\N	\N	\N	First Year
PCS108	1ME(CS)1 Course	\N	\N	\N	\N	First Year
PCS113	1ME(CS)1 Course	\N	\N	\N	\N	First Year
MCA312	2MCA2 Course	\N	\N	\N	\N	First Year
MSR	MSC BTD 2nd Year Course	\N	\N	\N	\N	First Year
PPB	M.E. STRUCTURES Ist SEM Course	\N	\N	\N	\N	First Year
PAI104	1MEAI 2 Course	\N	\N	\N	\N	First Year
JTK	MSc(PHY) 2 Course	\N	\N	\N	\N	First Year
PD	MSC BTD 1st Year Course	\N	\N	\N	\N	First Year
PCE104	M.E. STRUCTURES Ist SEM Course	\N	\N	\N	\N	First Year
DS	PG-MEE (Mechanical) Course	\N	\N	\N	\N	First Year
MCA203	2MCA2 Course	\N	\N	\N	\N	First Year
PHU301	MS 2(BT1) Course	\N	\N	\N	\N	First Year
RKU	MSc(PHY) 2 Course	\N	\N	\N	\N	First Year
STEP-F	MS 2(BT1) Course	\N	\N	\N	\N	First Year
PBT315	MS 2(BT1) Course	\N	\N	\N	\N	First Year
PCD106	PG-MEE (Mechanical) Course	\N	\N	\N	\N	First Year
DMC007	P.H.D Course	\N	\N	\N	\N	First Year
PCY317	MSC IInd Yr CHEM Course	\N	\N	\N	\N	First Year
PMA102	M.Tech. (EST) Course	\N	\N	\N	\N	First Year
MCA421	2MCA3 Course	\N	\N	\N	\N	First Year
SS	MSC BTD 1st Year Course	\N	\N	\N	\N	First Year
PMC303	2ND YEAR Course	\N	\N	\N	\N	First Year
CORE	MS 2(BT1) Course	\N	\N	\N	\N	First Year
R	M.E. TRANSPORTATION Ist SEM Course	\N	\N	\N	\N	First Year
PMC206	2ND YEAR Course	\N	\N	\N	\N	First Year
PHU002	G1 Course	\N	\N	\N	\N	First Year
PBT314	MSC BTD 2nd Year Course	\N	\N	\N	\N	First Year
SDS	MSC BTD 2nd Year Course	\N	\N	\N	\N	First Year
PVL112	MTECH VLSI Course	\N	\N	\N	\N	First Year
PPH312	G1 Course	\N	\N	\N	\N	First Year
MCA103	1MCA 1 Course	\N	\N	\N	\N	First Year
AKR	MSC BTD 2nd Year Course	\N	\N	\N	\N	First Year
PEV102	1ST YEAR(EIED) Course	\N	\N	\N	\N	First Year
PHU004	1ME(CS)1 Course	\N	\N	\N	\N	First Year
PAI106	1MEAI 1 Course	\N	\N	\N	\N	First Year
PBT113	MS 1(BT1) Course	\N	\N	\N	\N	First Year
PCE103	M.E. STRUCTURES Ist SEM Course	\N	\N	\N	\N	First Year
PVL111	MTECH VLSI Course	\N	\N	\N	\N	First Year
DSH	MSC IInd Yr CHEM Course	\N	\N	\N	\N	First Year
PES111	M.Tech. (EST) Course	\N	\N	\N	\N	First Year
BIOPRO	M.Tech. 1 (BT) Course	\N	\N	\N	\N	First Year
PCE102	M.E. STRUCTURES Ist SEM Course	\N	\N	\N	\N	First Year
PEV103	1ST YEAR(EIED) Course	\N	\N	\N	\N	First Year
VJK	PG-MEE (Mechanical) Course	\N	\N	\N	\N	First Year
PCL108	PG-MEE (Mechanical) Course	\N	\N	\N	\N	First Year
PCD216	PG-MEE (Mechanical) Course	\N	\N	\N	\N	First Year
PMA304	2ND YEAR Course	\N	\N	\N	\N	First Year
NKW	M.E. STRUCTURES Ist SEM Course	\N	\N	\N	\N	First Year
STEPLA	M.Tech. 1 (BT) Course	\N	\N	\N	\N	First Year
PBY107	M.Tech. 1 (BT) Course	\N	\N	\N	\N	First Year
G319	G1 Course	\N	\N	\N	\N	First Year
PVL103	MTECH VLSI Course	\N	\N	\N	\N	First Year
TNC	M.E. TRANSPORTATION Ist SEM Course	\N	\N	\N	\N	First Year
PMC306	2ND YEAR Course	\N	\N	\N	\N	First Year
PBT115	MS 1(BT1) Course	\N	\N	\N	\N	First Year
PAI102	1MEAI 2 Course	\N	\N	\N	\N	First Year
PAI103	1MEAI 2 Course	\N	\N	\N	\N	First Year
PBY105	M.Tech. 1 (BT) Course	\N	\N	\N	\N	First Year
MN	M.E. TRANSPORTATION Ist SEM Course	\N	\N	\N	\N	First Year
TRN	M.E. STRUCTURES Ist SEM Course	\N	\N	\N	\N	First Year
PIMXXX	MSC Ist Yr CHEM Course	\N	\N	\N	\N	First Year
DG	MSC BTD 1st Year Course	\N	\N	\N	\N	First Year
PCD103	PG-MEE (Mechanical) Course	\N	\N	\N	\N	First Year
PCY302	MSC IInd Yr CHEM Course	\N	\N	\N	\N	First Year
PMA301	2ND YEAR Course	\N	\N	\N	\N	First Year
PCY326	MSC IInd Yr CHEM Course	\N	\N	\N	\N	First Year
PCY322	MSC IInd Yr CHEM Course	\N	\N	\N	\N	First Year
DMC013	P.H.D Course	\N	\N	\N	\N	First Year
PPH303	G1 Course	\N	\N	\N	\N	First Year
RSQ	M.E. STRUCTURES Ist SEM Course	\N	\N	\N	\N	First Year
PHY103	G1 Course	\N	\N	\N	\N	First Year
PBY106	M.Tech. 1 (BT) Course	\N	\N	\N	\N	First Year
PTK	M.E. STRUCTURES Ist SEM Course	\N	\N	\N	\N	First Year
PPH308	G1 Course	\N	\N	\N	\N	First Year
PMC331	2ND YEAR Course	\N	\N	\N	\N	First Year
PCD107	PG-MEE (Mechanical) Course	\N	\N	\N	\N	First Year
PES117	M.Tech. (EST) Course	\N	\N	\N	\N	First Year
PCD312	PG-MEE (Mechanical) Course	\N	\N	\N	\N	First Year
BB	M.Tech. BTD Course	\N	\N	\N	\N	First Year
PTE107	M.E. TRANSPORTATION Ist SEM Course	\N	\N	\N	\N	First Year
MCA107	1MCA 1 Course	\N	\N	\N	\N	First Year
PMA303	2ND YEAR Course	\N	\N	\N	\N	First Year
PCY308	MSC IInd Yr CHEM Course	\N	\N	\N	\N	First Year
PHO002	G1 Course	\N	\N	\N	\N	First Year
PTE105	M.E. TRANSPORTATION Ist SEM Course	\N	\N	\N	\N	First Year
TA	MS 2(BT2) Course	\N	\N	\N	\N	First Year
PES118	M.Tech. (EST) Course	\N	\N	\N	\N	First Year
PCY327	MSC IInd Yr CHEM Course	\N	\N	\N	\N	First Year
MCA214	2MCA 1 Course	\N	\N	\N	\N	First Year
PCE101	M.E. STRUCTURES Ist SEM Course	\N	\N	\N	\N	First Year
JSS	PG-MEE (Mechanical) Course	\N	\N	\N	\N	First Year
PCYXXX	MSC Ist Yr CHEM Course	\N	\N	\N	\N	First Year
PEV105	1ST YEAR(EIED) Course	\N	\N	\N	\N	First Year
PTE102	M.E. TRANSPORTATION Ist SEM Course	\N	\N	\N	\N	First Year
PMA206	2ND YEAR Course	\N	\N	\N	\N	First Year
PES116	M.Tech. (EST) Course	\N	\N	\N	\N	First Year
PIM101	MS 1(BT1) Course	\N	\N	\N	\N	First Year
JPR	M.Tech. BTD Course	\N	\N	\N	\N	First Year
PBY108	M.Tech. 1 (BT) Course	\N	\N	\N	\N	First Year
PVL204	MTECH VLSI Course	\N	\N	\N	\N	First Year
UCB009	CHEMISTRY	3	0	2	4.0	EVD
UMA022	CALCULUS FOR ENGINEERS	3	1	0	3.5	EVD
UMA015	UMA015	\N	\N	\N	\N	Academic
UBMXXX	UBMXXX	\N	\N	\N	\N	Academic
UHU003	PROFESSIONAL COMMUNICATION	2	0	2	3.0	ECE
UPH013	PHYSICS	3	1	2	4.5	EVD
UCB028	UCB028	\N	\N	\N	\N	Academic
UBT008	UBT008	\N	\N	\N	\N	Academic
UMA005	UMA005	\N	\N	\N	\N	Academic
LAB-1	LAB-1	\N	\N	\N	\N	Academic
TRN/AP	TRN/AP	\N	\N	\N	\N	Academic
APC3	APC3	\N	\N	\N	\N	Academic
AMR	AMR	\N	\N	\N	\N	Academic
UPH014	PHYSICS FOR COMPIUTING SCIENCE	3	1	2	4.5	COBS
UCT101	DISCRETE MATHEMATICS	3	1	0	3.5	COBS
UCT102	PROBABILITY AND STATISTICS	3	0	0	3.0	COBS
UCT104	FUNDAMENTALS OF COMPUTER SCIENCE	3	0	2	4.0	COBS
UHU011	UHU011	\N	\N	\N	\N	Academic
LAB-3	LAB-3	\N	\N	\N	\N	Academic
UES102	MANUFACTURING PROCESSES	2	0	2	3.0	ECE
`	`	\N	\N	\N	\N	Academic
UMA023	Differential Equations and Linear Algebra	0	0	0	3.0	COE
APC2	APC2	\N	\N	\N	\N	Academic
MNK/AP	MNK/AP	\N	\N	\N	\N	Academic
RF2	RF2	\N	\N	\N	\N	Academic
APC8	APC8	\N	\N	\N	\N	Academic
UCB008	UCB008	\N	\N	\N	\N	Academic
PWS	PWS	\N	\N	\N	\N	Academic
PKC	PKC	\N	\N	\N	\N	Academic
AM	AM	\N	\N	\N	\N	Academic
RKY	RKY	\N	\N	\N	\N	Academic
NDS	NDS	\N	\N	\N	\N	Academic
.	.	\N	\N	\N	\N	Academic
VJ	VJ	\N	\N	\N	\N	Academic
SBH	SBH	\N	\N	\N	\N	Academic
PCY	PCY	\N	\N	\N	\N	Academic
MNP/AP	MNP/AP	\N	\N	\N	\N	Academic
APC7	APC7	\N	\N	\N	\N	Academic
LAB(CD	LAB(CD	\N	\N	\N	\N	Academic
LAB-2	LAB-2	\N	\N	\N	\N	Academic
HH	HH	\N	\N	\N	\N	Academic
UBT802	UBT802	\N	\N	\N	\N	Academic
UBT610	UBT610	\N	\N	\N	\N	Academic
UBT832	UBT832	\N	\N	\N	\N	Academic
UHU049	UHU049	\N	\N	\N	\N	Academic
UHU047	FINANCIAL MANAGEMENT	2	1	0	2.5	COBS
UCT732	UCT732	\N	\N	\N	\N	Academic
UCT701	UCT701	\N	\N	\N	\N	Academic
ANS	ANS	\N	\N	\N	\N	Academic
UCT703	IT PROJECT MANAGEMENT	3	0	2	4.0	COBS
UHU048	HUMAN RESOURCE MANAGEMENT	2	0	2	3.0	COBS
LC27	LC27	\N	\N	\N	\N	Academic
NAK	NAK	\N	\N	\N	\N	Academic
UCT723	CRYPTOLOGY	2	1	2	3.5	COBS
UCT702	IT WORKSHOP SKYLAB/MATLAB	1	0	2	2.0	COBS
UCT721	COGNITIVE SCIENCE & ANALYTICS	2	1	2	3.5	COBS
UCS802	COMPILER CONSTRUCTION	3	0	2	4.0	COPC
UHU005	HUMANITIES FOR ENGINEERS	2	0	2	3.0	ECE
LC16	LC16	\N	\N	\N	\N	Academic
LC15	LC15	\N	\N	\N	\N	Academic
UCS750	COMPUTER HACKING AND FORENSIC INVESTIGATION	2	0	2	3.0	COPC
LC22	LC22	\N	\N	\N	\N	Academic
UCS751	SIMULATION & MODELLING	2	0	2	3.0	COPC
SM	SM	\N	\N	\N	\N	Academic
LC24	LC24	\N	\N	\N	\N	Academic
UMC743	QUANTITATIVE AND STATISTICAL METHODS FOR FINANCE	2	0	2	3.0	COPC
LC25	LC25	\N	\N	\N	\N	Academic
LC18	LC18	\N	\N	\N	\N	Academic
LC17	LC17	\N	\N	\N	\N	Academic
MNU	MNU	\N	\N	\N	\N	Academic
LC19	LC19	\N	\N	\N	\N	Academic
UCS752	AUGMENTED AND VIRTUAL REALITY	2	0	2	3.0	COPC
AS	AS	\N	\N	\N	\N	Academic
LC20	LC20	\N	\N	\N	\N	Academic
LC21	LC21	\N	\N	\N	\N	Academic
UCS745	CLOUD & DEVOPS	2	0	2	3.0	COPC
LC26	LC26	\N	\N	\N	\N	Academic
UCS748	GENERATIVE AI	2	0	2	3.0	COPC
UEC720	UEC720	\N	\N	\N	\N	Academic
UEC719	5G WIRELESS COMMUNICATION	3	0	2	4.0	ECE
UEC630	UEC630	\N	\N	\N	\N	Academic
UEC752	IC FABRICATION TECHNOLOGY	2	0	2	3.0	ECE
.0.	.0.	\N	\N	\N	\N	Academic
ULC703	ULC703	\N	\N	\N	\N	Academic
ULC701	ULC701	\N	\N	\N	\N	Academic
ULC603	ULC603	\N	\N	\N	\N	Academic
UCS646	GAME DESIGN & DEVELOPMENT	2	0	2	3.0	COPC
UEI801	UEI801	\N	\N	\N	\N	Academic
UEI735	UEI735	\N	\N	\N	\N	Academic
?/UEI7	?/UEI7	\N	\N	\N	\N	Academic
\.


--
-- Data for Name: course_elective; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.course_elective (elective_id, course_id, program, basket_name, focus_area, bucket_name, elective_type, semester, elective_label) FROM stdin;
1	UCS531	COE	ELECTIVE I	High Performance Computing	High Performance Computing	MAIN	5	Elective I
2	UCS635	COE	ELECTIVE II	High Performance Computing	High Performance Computing	MAIN	6	Elective II
3	UCS645	COE	ELECTIVE III	High Performance Computing	High Performance Computing	MAIN	6	Elective III
4	UCS751	COE	ELECTIVE IV	High Performance Computing	High Performance Computing	MAIN	7	Elective IV
5	UCS532	COE	ELECTIVE I	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	5	Elective I
6	UCS636	COE	ELECTIVE II	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	6	Elective II
7	UCS646	COE	ELECTIVE III	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	6	Elective III
8	UCS752	COE	ELECTIVE IV	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	7	Elective IV
9	UCS534	COE	ELECTIVE I	Information and Cyber Security	Information and Cyber Security	MAIN	5	Elective I
10	UCS638	COE	ELECTIVE II	Information and Cyber Security	Information and Cyber Security	MAIN	6	Elective II
11	UCS648	COE	ELECTIVE III	Information and Cyber Security	Information and Cyber Security	MAIN	6	Elective III
12	UCS754	COE	ELECTIVE IV	Information and Cyber Security	Information and Cyber Security	MAIN	7	Elective IV
13	UMC512	COE	ELECTIVE I	Mathematics and Computing	Mathematics and Computing	MAIN	5	Elective I
14	UMC622	COE	ELECTIVE II	Mathematics and Computing	Mathematics and Computing	MAIN	6	Elective II
15	UMC632	COE	ELECTIVE III	Mathematics and Computing	Mathematics and Computing	MAIN	6	Elective III
16	UMC742	COE	ELECTIVE IV	Mathematics and Computing	Mathematics and Computing	MAIN	7	Elective IV
17	UCS548	COE	ELECTIVE I	Data Science	Data Science	MAIN	5	Elective I
18	UCS654	COE	ELECTIVE II	Data Science	Data Science	MAIN	6	Elective II
19	UCS761	COE	ELECTIVE III	Data Science	Data Science	MAIN	6	Elective III
20	UCS772	COE	ELECTIVE IV	Data Science	Data Science	MAIN	7	Elective IV
21	UCS539	COE	ELECTIVE I	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	5	Elective I
22	UCS675	COE	ELECTIVE II	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	6	Elective II
23	UCS658	COE	ELECTIVE III	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	6	Elective III
24	UMC743	COE	ELECTIVE IV	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	7	Elective IV
25	UCS537	COE	ELECTIVE I	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	5	Elective I
26	UCS659	COE	ELECTIVE II	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	6	Elective II
27	UCS660	COE	ELECTIVE III	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	6	Elective III
28	UCS758	COE	ELECTIVE IV	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	7	Elective IV
29	UCS542	COE	ELECTIVE I	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	5	Elective I
30	UCS661	COE	ELECTIVE II	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	6	Elective II
31	UCS662	COE	ELECTIVE III	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	6	Elective III
32	UCS745	COE	ELECTIVE IV	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	7	Elective IV
33	UCS551	COE	ELECTIVE I	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	5	Elective I
34	UCS664	COE	ELECTIVE II	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	6	Elective II
35	UCS749	COE	ELECTIVE III	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	6	Elective III
36	UCS748	COE	ELECTIVE IV	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	7	Elective IV
37	UCS547	COE	ELECTIVE I	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	5	Elective I
38	UCS668	COE	ELECTIVE II	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	6	Elective II
39	UCS671	COE	ELECTIVE III	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	6	Elective III
40	UCS760	COE	ELECTIVE IV	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	7	Elective IV
41	UCS550	COE	ELECTIVE I	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	5	Elective I
42	UCS673	COE	ELECTIVE II	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	6	Elective II
43	UCS674	COE	ELECTIVE III	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	6	Elective III
44	UCS750	COE	ELECTIVE IV	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	7	Elective IV
45	UEC646	COE	ELECTIVE I	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	5	Elective I
46	UCS678	COE	ELECTIVE II	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	6	Elective II
47	UCS679	COE	ELECTIVE III	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	6	Elective III
48	UCS762	COE	ELECTIVE IV	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	7	Elective IV
49	UHU016	COE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
50	UHU017	COE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
51	UHU018	COE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
52	UCS002	COE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
53	UPH064	COE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
54	UEN006	COE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
55	UMA069	COE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
56	UBT510	COE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
57	UMA070	COE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
58	UTD004	COE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
59	UHU051	COE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
60	UCS701	COE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
61	UCS617	COE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
62	UMA035	COE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
63	UCS531	COPC	ELECTIVE I	High Performance Computing	High Performance Computing	MAIN	5	Elective I
64	UCS635	COPC	ELECTIVE II	High Performance Computing	High Performance Computing	MAIN	6	Elective II
65	UCS645	COPC	ELECTIVE III	High Performance Computing	High Performance Computing	MAIN	6	Elective III
66	UCS751	COPC	ELECTIVE IV	High Performance Computing	High Performance Computing	MAIN	7	Elective IV
67	UCS532	COPC	ELECTIVE I	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	5	Elective I
68	UCS636	COPC	ELECTIVE II	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	6	Elective II
69	UCS646	COPC	ELECTIVE III	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	6	Elective III
70	UCS752	COPC	ELECTIVE IV	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	7	Elective IV
71	UCS534	COPC	ELECTIVE I	Information and Cyber Security	Information and Cyber Security	MAIN	5	Elective I
72	UCS638	COPC	ELECTIVE II	Information and Cyber Security	Information and Cyber Security	MAIN	6	Elective II
73	UCS648	COPC	ELECTIVE III	Information and Cyber Security	Information and Cyber Security	MAIN	6	Elective III
74	UCS754	COPC	ELECTIVE IV	Information and Cyber Security	Information and Cyber Security	MAIN	7	Elective IV
75	UMC512	COPC	ELECTIVE I	Mathematics and Computing	Mathematics and Computing	MAIN	5	Elective I
76	UMC622	COPC	ELECTIVE II	Mathematics and Computing	Mathematics and Computing	MAIN	6	Elective II
77	UMC632	COPC	ELECTIVE III	Mathematics and Computing	Mathematics and Computing	MAIN	6	Elective III
78	UMC742	COPC	ELECTIVE IV	Mathematics and Computing	Mathematics and Computing	MAIN	7	Elective IV
79	UCS548	COPC	ELECTIVE I	Data Science	Data Science	MAIN	5	Elective I
80	UCS654	COPC	ELECTIVE II	Data Science	Data Science	MAIN	6	Elective II
81	UCS761	COPC	ELECTIVE III	Data Science	Data Science	MAIN	6	Elective III
82	UCS772	COPC	ELECTIVE IV	Data Science	Data Science	MAIN	7	Elective IV
83	UCS539	COPC	ELECTIVE I	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	5	Elective I
84	UCS675	COPC	ELECTIVE II	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	6	Elective II
85	UCS658	COPC	ELECTIVE III	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	6	Elective III
86	UMC743	COPC	ELECTIVE IV	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	7	Elective IV
87	UCS537	COPC	ELECTIVE I	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	5	Elective I
88	UCS659	COPC	ELECTIVE II	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	6	Elective II
89	UCS660	COPC	ELECTIVE III	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	6	Elective III
90	UCS758	COPC	ELECTIVE IV	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	7	Elective IV
91	UCS542	COPC	ELECTIVE I	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	5	Elective I
92	UCS661	COPC	ELECTIVE II	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	6	Elective II
93	UCS662	COPC	ELECTIVE III	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	6	Elective III
94	UCS745	COPC	ELECTIVE IV	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	7	Elective IV
95	UCS551	COPC	ELECTIVE I	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	5	Elective I
96	UCS664	COPC	ELECTIVE II	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	6	Elective II
97	UCS749	COPC	ELECTIVE III	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	6	Elective III
98	UCS748	COPC	ELECTIVE IV	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	7	Elective IV
99	UCS547	COPC	ELECTIVE I	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	5	Elective I
100	UCS668	COPC	ELECTIVE II	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	6	Elective II
101	UCS671	COPC	ELECTIVE III	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	6	Elective III
102	UCS760	COPC	ELECTIVE IV	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	7	Elective IV
103	UCS550	COPC	ELECTIVE I	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	5	Elective I
104	UCS673	COPC	ELECTIVE II	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	6	Elective II
105	UCS674	COPC	ELECTIVE III	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	6	Elective III
160	UCS748	AIML	ELECTIVE IV	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	7	Elective IV
106	UCS750	COPC	ELECTIVE IV	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	7	Elective IV
107	UEC646	COPC	ELECTIVE I	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	5	Elective I
108	UCS678	COPC	ELECTIVE II	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	6	Elective II
109	UCS679	COPC	ELECTIVE III	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	6	Elective III
110	UCS762	COPC	ELECTIVE IV	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	7	Elective IV
111	UHU016	COPC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
112	UHU017	COPC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
113	UHU018	COPC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
114	UCS002	COPC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
115	UPH064	COPC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
116	UEN006	COPC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
117	UMA069	COPC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
118	UBT510	COPC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
119	UMA070	COPC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
120	UTD004	COPC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
121	UHU051	COPC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
122	UCS701	COPC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
123	UCS617	COPC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
124	UMA035	COPC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
125	UCS531	AIML	ELECTIVE I	High Performance Computing	High Performance Computing	MAIN	5	Elective I
126	UCS635	AIML	ELECTIVE II	High Performance Computing	High Performance Computing	MAIN	6	Elective II
127	UCS645	AIML	ELECTIVE III	High Performance Computing	High Performance Computing	MAIN	6	Elective III
128	UCS751	AIML	ELECTIVE IV	High Performance Computing	High Performance Computing	MAIN	7	Elective IV
129	UCS532	AIML	ELECTIVE I	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	5	Elective I
130	UCS636	AIML	ELECTIVE II	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	6	Elective II
131	UCS646	AIML	ELECTIVE III	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	6	Elective III
132	UCS752	AIML	ELECTIVE IV	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	7	Elective IV
133	UCS534	AIML	ELECTIVE I	Information and Cyber Security	Information and Cyber Security	MAIN	5	Elective I
134	UCS638	AIML	ELECTIVE II	Information and Cyber Security	Information and Cyber Security	MAIN	6	Elective II
135	UCS648	AIML	ELECTIVE III	Information and Cyber Security	Information and Cyber Security	MAIN	6	Elective III
136	UCS754	AIML	ELECTIVE IV	Information and Cyber Security	Information and Cyber Security	MAIN	7	Elective IV
137	UMC512	AIML	ELECTIVE I	Mathematics and Computing	Mathematics and Computing	MAIN	5	Elective I
138	UMC622	AIML	ELECTIVE II	Mathematics and Computing	Mathematics and Computing	MAIN	6	Elective II
139	UMC632	AIML	ELECTIVE III	Mathematics and Computing	Mathematics and Computing	MAIN	6	Elective III
140	UMC742	AIML	ELECTIVE IV	Mathematics and Computing	Mathematics and Computing	MAIN	7	Elective IV
141	UCS548	AIML	ELECTIVE I	Data Science	Data Science	MAIN	5	Elective I
142	UCS654	AIML	ELECTIVE II	Data Science	Data Science	MAIN	6	Elective II
143	UCS761	AIML	ELECTIVE III	Data Science	Data Science	MAIN	6	Elective III
144	UCS772	AIML	ELECTIVE IV	Data Science	Data Science	MAIN	7	Elective IV
145	UCS539	AIML	ELECTIVE I	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	5	Elective I
146	UCS675	AIML	ELECTIVE II	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	6	Elective II
147	UCS658	AIML	ELECTIVE III	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	6	Elective III
148	UMC743	AIML	ELECTIVE IV	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	7	Elective IV
149	UCS537	AIML	ELECTIVE I	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	5	Elective I
150	UCS659	AIML	ELECTIVE II	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	6	Elective II
151	UCS660	AIML	ELECTIVE III	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	6	Elective III
152	UCS758	AIML	ELECTIVE IV	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	7	Elective IV
153	UCS542	AIML	ELECTIVE I	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	5	Elective I
154	UCS661	AIML	ELECTIVE II	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	6	Elective II
155	UCS662	AIML	ELECTIVE III	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	6	Elective III
156	UCS745	AIML	ELECTIVE IV	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	7	Elective IV
157	UCS551	AIML	ELECTIVE I	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	5	Elective I
158	UCS664	AIML	ELECTIVE II	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	6	Elective II
159	UCS749	AIML	ELECTIVE III	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	6	Elective III
161	UCS547	AIML	ELECTIVE I	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	5	Elective I
162	UCS668	AIML	ELECTIVE II	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	6	Elective II
163	UCS671	AIML	ELECTIVE III	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	6	Elective III
164	UCS760	AIML	ELECTIVE IV	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	7	Elective IV
165	UCS550	AIML	ELECTIVE I	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	5	Elective I
166	UCS673	AIML	ELECTIVE II	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	6	Elective II
167	UCS674	AIML	ELECTIVE III	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	6	Elective III
168	UCS750	AIML	ELECTIVE IV	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	7	Elective IV
169	UEC646	AIML	ELECTIVE I	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	5	Elective I
170	UCS678	AIML	ELECTIVE II	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	6	Elective II
171	UCS679	AIML	ELECTIVE III	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	6	Elective III
172	UCS762	AIML	ELECTIVE IV	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	7	Elective IV
173	UHU016	AIML	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
174	UHU017	AIML	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
175	UHU018	AIML	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
176	UCS002	AIML	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
177	UPH064	AIML	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
178	UEN006	AIML	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
179	UMA069	AIML	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
180	UBT510	AIML	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
181	UMA070	AIML	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
182	UTD004	AIML	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
183	UHU051	AIML	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
184	UCS701	AIML	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
185	UCS617	AIML	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
186	UMA035	AIML	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
187	UCS531	AIDS	ELECTIVE I	High Performance Computing	High Performance Computing	MAIN	5	Elective I
188	UCS635	AIDS	ELECTIVE II	High Performance Computing	High Performance Computing	MAIN	6	Elective II
189	UCS645	AIDS	ELECTIVE III	High Performance Computing	High Performance Computing	MAIN	6	Elective III
190	UCS751	AIDS	ELECTIVE IV	High Performance Computing	High Performance Computing	MAIN	7	Elective IV
191	UCS532	AIDS	ELECTIVE I	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	5	Elective I
192	UCS636	AIDS	ELECTIVE II	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	6	Elective II
193	UCS646	AIDS	ELECTIVE III	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	6	Elective III
194	UCS752	AIDS	ELECTIVE IV	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	7	Elective IV
195	UCS534	AIDS	ELECTIVE I	Information and Cyber Security	Information and Cyber Security	MAIN	5	Elective I
196	UCS638	AIDS	ELECTIVE II	Information and Cyber Security	Information and Cyber Security	MAIN	6	Elective II
197	UCS648	AIDS	ELECTIVE III	Information and Cyber Security	Information and Cyber Security	MAIN	6	Elective III
198	UCS754	AIDS	ELECTIVE IV	Information and Cyber Security	Information and Cyber Security	MAIN	7	Elective IV
199	UMC512	AIDS	ELECTIVE I	Mathematics and Computing	Mathematics and Computing	MAIN	5	Elective I
200	UMC622	AIDS	ELECTIVE II	Mathematics and Computing	Mathematics and Computing	MAIN	6	Elective II
201	UMC632	AIDS	ELECTIVE III	Mathematics and Computing	Mathematics and Computing	MAIN	6	Elective III
202	UMC742	AIDS	ELECTIVE IV	Mathematics and Computing	Mathematics and Computing	MAIN	7	Elective IV
203	UCS548	AIDS	ELECTIVE I	Data Science	Data Science	MAIN	5	Elective I
204	UCS654	AIDS	ELECTIVE II	Data Science	Data Science	MAIN	6	Elective II
205	UCS761	AIDS	ELECTIVE III	Data Science	Data Science	MAIN	6	Elective III
206	UCS772	AIDS	ELECTIVE IV	Data Science	Data Science	MAIN	7	Elective IV
207	UCS539	AIDS	ELECTIVE I	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	5	Elective I
208	UCS675	AIDS	ELECTIVE II	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	6	Elective II
209	UCS658	AIDS	ELECTIVE III	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	6	Elective III
210	UMC743	AIDS	ELECTIVE IV	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	7	Elective IV
211	UCS537	AIDS	ELECTIVE I	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	5	Elective I
212	UCS659	AIDS	ELECTIVE II	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	6	Elective II
213	UCS660	AIDS	ELECTIVE III	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	6	Elective III
214	UCS758	AIDS	ELECTIVE IV	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	7	Elective IV
215	UCS542	AIDS	ELECTIVE I	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	5	Elective I
216	UCS661	AIDS	ELECTIVE II	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	6	Elective II
217	UCS662	AIDS	ELECTIVE III	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	6	Elective III
218	UCS745	AIDS	ELECTIVE IV	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	7	Elective IV
219	UCS551	AIDS	ELECTIVE I	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	5	Elective I
220	UCS664	AIDS	ELECTIVE II	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	6	Elective II
221	UCS749	AIDS	ELECTIVE III	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	6	Elective III
222	UCS748	AIDS	ELECTIVE IV	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	7	Elective IV
223	UCS547	AIDS	ELECTIVE I	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	5	Elective I
224	UCS668	AIDS	ELECTIVE II	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	6	Elective II
225	UCS671	AIDS	ELECTIVE III	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	6	Elective III
226	UCS760	AIDS	ELECTIVE IV	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	7	Elective IV
227	UCS550	AIDS	ELECTIVE I	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	5	Elective I
228	UCS673	AIDS	ELECTIVE II	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	6	Elective II
229	UCS674	AIDS	ELECTIVE III	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	6	Elective III
230	UCS750	AIDS	ELECTIVE IV	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	7	Elective IV
231	UEC646	AIDS	ELECTIVE I	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	5	Elective I
232	UCS678	AIDS	ELECTIVE II	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	6	Elective II
233	UCS679	AIDS	ELECTIVE III	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	6	Elective III
234	UCS762	AIDS	ELECTIVE IV	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	7	Elective IV
235	UHU016	AIDS	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
236	UHU017	AIDS	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
237	UHU018	AIDS	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
238	UCS002	AIDS	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
239	UPH064	AIDS	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
240	UEN006	AIDS	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
241	UMA069	AIDS	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
242	UBT510	AIDS	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
243	UMA070	AIDS	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
244	UTD004	AIDS	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
245	UHU051	AIDS	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
246	UCS701	AIDS	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
247	UCS617	AIDS	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
248	UMA035	AIDS	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
249	UCS531	CSE	ELECTIVE I	High Performance Computing	High Performance Computing	MAIN	5	Elective I
250	UCS635	CSE	ELECTIVE II	High Performance Computing	High Performance Computing	MAIN	6	Elective II
251	UCS645	CSE	ELECTIVE III	High Performance Computing	High Performance Computing	MAIN	6	Elective III
252	UCS751	CSE	ELECTIVE IV	High Performance Computing	High Performance Computing	MAIN	7	Elective IV
253	UCS532	CSE	ELECTIVE I	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	5	Elective I
254	UCS636	CSE	ELECTIVE II	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	6	Elective II
255	UCS646	CSE	ELECTIVE III	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	6	Elective III
256	UCS752	CSE	ELECTIVE IV	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	7	Elective IV
257	UCS534	CSE	ELECTIVE I	Information and Cyber Security	Information and Cyber Security	MAIN	5	Elective I
258	UCS638	CSE	ELECTIVE II	Information and Cyber Security	Information and Cyber Security	MAIN	6	Elective II
259	UCS648	CSE	ELECTIVE III	Information and Cyber Security	Information and Cyber Security	MAIN	6	Elective III
260	UCS754	CSE	ELECTIVE IV	Information and Cyber Security	Information and Cyber Security	MAIN	7	Elective IV
261	UMC512	CSE	ELECTIVE I	Mathematics and Computing	Mathematics and Computing	MAIN	5	Elective I
262	UMC622	CSE	ELECTIVE II	Mathematics and Computing	Mathematics and Computing	MAIN	6	Elective II
263	UMC632	CSE	ELECTIVE III	Mathematics and Computing	Mathematics and Computing	MAIN	6	Elective III
264	UMC742	CSE	ELECTIVE IV	Mathematics and Computing	Mathematics and Computing	MAIN	7	Elective IV
265	UCS548	CSE	ELECTIVE I	Data Science	Data Science	MAIN	5	Elective I
266	UCS654	CSE	ELECTIVE II	Data Science	Data Science	MAIN	6	Elective II
267	UCS761	CSE	ELECTIVE III	Data Science	Data Science	MAIN	6	Elective III
268	UCS772	CSE	ELECTIVE IV	Data Science	Data Science	MAIN	7	Elective IV
269	UCS539	CSE	ELECTIVE I	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	5	Elective I
270	UCS675	CSE	ELECTIVE II	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	6	Elective II
271	UCS658	CSE	ELECTIVE III	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	6	Elective III
272	UMC743	CSE	ELECTIVE IV	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	7	Elective IV
273	UCS537	CSE	ELECTIVE I	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	5	Elective I
274	UCS659	CSE	ELECTIVE II	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	6	Elective II
275	UCS660	CSE	ELECTIVE III	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	6	Elective III
276	UCS758	CSE	ELECTIVE IV	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	7	Elective IV
277	UCS542	CSE	ELECTIVE I	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	5	Elective I
278	UCS661	CSE	ELECTIVE II	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	6	Elective II
279	UCS662	CSE	ELECTIVE III	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	6	Elective III
280	UCS745	CSE	ELECTIVE IV	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	7	Elective IV
281	UCS551	CSE	ELECTIVE I	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	5	Elective I
282	UCS664	CSE	ELECTIVE II	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	6	Elective II
283	UCS749	CSE	ELECTIVE III	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	6	Elective III
284	UCS748	CSE	ELECTIVE IV	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	7	Elective IV
285	UCS547	CSE	ELECTIVE I	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	5	Elective I
286	UCS668	CSE	ELECTIVE II	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	6	Elective II
287	UCS671	CSE	ELECTIVE III	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	6	Elective III
288	UCS760	CSE	ELECTIVE IV	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	7	Elective IV
289	UCS550	CSE	ELECTIVE I	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	5	Elective I
290	UCS673	CSE	ELECTIVE II	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	6	Elective II
291	UCS674	CSE	ELECTIVE III	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	6	Elective III
292	UCS750	CSE	ELECTIVE IV	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	7	Elective IV
293	UEC646	CSE	ELECTIVE I	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	5	Elective I
294	UCS678	CSE	ELECTIVE II	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	6	Elective II
295	UCS679	CSE	ELECTIVE III	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	6	Elective III
296	UCS762	CSE	ELECTIVE IV	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	7	Elective IV
297	UHU016	CSE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
298	UHU017	CSE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
299	UHU018	CSE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
300	UCS002	CSE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
301	UPH064	CSE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
302	UEN006	CSE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
303	UMA069	CSE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
304	UBT510	CSE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
305	UMA070	CSE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
306	UTD004	CSE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
307	UHU051	CSE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
308	UCS701	CSE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
309	UCS617	CSE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
310	UMA035	CSE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
311	UCS531	GLOBAL	ELECTIVE I	High Performance Computing	High Performance Computing	MAIN	5	Elective I
312	UCS635	GLOBAL	ELECTIVE II	High Performance Computing	High Performance Computing	MAIN	6	Elective II
313	UCS645	GLOBAL	ELECTIVE III	High Performance Computing	High Performance Computing	MAIN	6	Elective III
314	UCS751	GLOBAL	ELECTIVE IV	High Performance Computing	High Performance Computing	MAIN	7	Elective IV
315	UCS532	GLOBAL	ELECTIVE I	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	5	Elective I
316	UCS636	GLOBAL	ELECTIVE II	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	6	Elective II
317	UCS646	GLOBAL	ELECTIVE III	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	6	Elective III
318	UCS752	GLOBAL	ELECTIVE IV	Computer Animation and Gaming	Computer Animation and Gaming	MAIN	7	Elective IV
319	UCS534	GLOBAL	ELECTIVE I	Information and Cyber Security	Information and Cyber Security	MAIN	5	Elective I
320	UCS638	GLOBAL	ELECTIVE II	Information and Cyber Security	Information and Cyber Security	MAIN	6	Elective II
321	UCS648	GLOBAL	ELECTIVE III	Information and Cyber Security	Information and Cyber Security	MAIN	6	Elective III
322	UCS754	GLOBAL	ELECTIVE IV	Information and Cyber Security	Information and Cyber Security	MAIN	7	Elective IV
323	UMC512	GLOBAL	ELECTIVE I	Mathematics and Computing	Mathematics and Computing	MAIN	5	Elective I
324	UMC622	GLOBAL	ELECTIVE II	Mathematics and Computing	Mathematics and Computing	MAIN	6	Elective II
325	UMC632	GLOBAL	ELECTIVE III	Mathematics and Computing	Mathematics and Computing	MAIN	6	Elective III
326	UMC742	GLOBAL	ELECTIVE IV	Mathematics and Computing	Mathematics and Computing	MAIN	7	Elective IV
327	UCS548	GLOBAL	ELECTIVE I	Data Science	Data Science	MAIN	5	Elective I
328	UCS654	GLOBAL	ELECTIVE II	Data Science	Data Science	MAIN	6	Elective II
329	UCS761	GLOBAL	ELECTIVE III	Data Science	Data Science	MAIN	6	Elective III
330	UCS772	GLOBAL	ELECTIVE IV	Data Science	Data Science	MAIN	7	Elective IV
331	UCS539	GLOBAL	ELECTIVE I	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	5	Elective I
332	UCS675	GLOBAL	ELECTIVE II	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	6	Elective II
333	UCS658	GLOBAL	ELECTIVE III	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	6	Elective III
334	UMC743	GLOBAL	ELECTIVE IV	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	7	Elective IV
335	UCS537	GLOBAL	ELECTIVE I	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	5	Elective I
336	UCS659	GLOBAL	ELECTIVE II	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	6	Elective II
337	UCS660	GLOBAL	ELECTIVE III	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	6	Elective III
338	UCS758	GLOBAL	ELECTIVE IV	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	7	Elective IV
339	UCS542	GLOBAL	ELECTIVE I	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	5	Elective I
340	UCS661	GLOBAL	ELECTIVE II	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	6	Elective II
341	UCS662	GLOBAL	ELECTIVE III	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	6	Elective III
342	UCS745	GLOBAL	ELECTIVE IV	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	7	Elective IV
343	UCS551	GLOBAL	ELECTIVE I	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	5	Elective I
344	UCS664	GLOBAL	ELECTIVE II	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	6	Elective II
345	UCS749	GLOBAL	ELECTIVE III	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	6	Elective III
346	UCS748	GLOBAL	ELECTIVE IV	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	7	Elective IV
347	UCS547	GLOBAL	ELECTIVE I	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	5	Elective I
348	UCS668	GLOBAL	ELECTIVE II	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	6	Elective II
349	UCS671	GLOBAL	ELECTIVE III	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	6	Elective III
350	UCS760	GLOBAL	ELECTIVE IV	Robotics and Edge AI (NVIDIA Collaboration)	Robotics and Edge AI (NVIDIA Collaboration)	MAIN	7	Elective IV
351	UCS550	GLOBAL	ELECTIVE I	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	5	Elective I
352	UCS673	GLOBAL	ELECTIVE II	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	6	Elective II
353	UCS674	GLOBAL	ELECTIVE III	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	6	Elective III
354	UCS750	GLOBAL	ELECTIVE IV	Cyber Forensics and Ethical Hacking (EC-Council)	Cyber Forensics and Ethical Hacking (EC-Council)	MAIN	7	Elective IV
355	UEC646	GLOBAL	ELECTIVE I	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	5	Elective I
356	UCS678	GLOBAL	ELECTIVE II	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	6	Elective II
357	UCS679	GLOBAL	ELECTIVE III	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	6	Elective III
358	UCS762	GLOBAL	ELECTIVE IV	Intelligent Transport Systems / Connected Vehicles	Intelligent Transport Systems / Connected Vehicles	MAIN	7	Elective IV
359	UHU016	GLOBAL	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
360	UHU017	GLOBAL	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
361	UHU018	GLOBAL	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
362	UCS002	GLOBAL	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
363	UPH064	GLOBAL	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
364	UEN006	GLOBAL	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
365	UMA069	GLOBAL	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
366	UBT510	GLOBAL	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
367	UMA070	GLOBAL	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
368	UTD004	GLOBAL	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
369	UHU051	GLOBAL	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
370	UCS701	GLOBAL	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
371	UCS617	GLOBAL	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
372	UMA035	GLOBAL	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
373	UCS539	ENC	ELECTIVE I	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	5	Elective I
374	UCS675	ENC	ELECTIVE II	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	6	Elective II
375	UCS537	ENC	ELECTIVE I	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	5	Elective I
376	UCS659	ENC	ELECTIVE II	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	6	Elective II
377	UCS542	ENC	ELECTIVE I	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	5	Elective I
378	UCS661	ENC	ELECTIVE II	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	6	Elective II
379	UCS551	ENC	ELECTIVE I	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	5	Elective I
380	UCS664	ENC	ELECTIVE II	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	6	Elective II
381	UCS547	ENC	ELECTIVE I	Edge AI & Robotics (NVIDIA Collaboration)	Edge AI & Robotics (NVIDIA Collaboration)	MAIN	5	Elective I
382	UCS668	ENC	ELECTIVE II	Edge AI & Robotics (NVIDIA Collaboration)	Edge AI & Robotics (NVIDIA Collaboration)	MAIN	6	Elective II
383	UEC646	ENC	ELECTIVE I	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	MAIN	5	Elective I
384	UEC647	ENC	ELECTIVE II	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	MAIN	6	Elective II
385	UME625	ENC	ELECTIVE III	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	MAIN	6	Elective III
386	UCS762	ENC	ELECTIVE IV	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	MAIN	7	Elective IV
387	UHU016	ENC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
388	UHU017	ENC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
389	UHU018	ENC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
390	UCS002	ENC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
391	UPH064	ENC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
392	UEN006	ENC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
393	UMA069	ENC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
394	UBT510	ENC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
395	UMA070	ENC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
396	UTD004	ENC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
397	UHU051	ENC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
398	UCS701	ENC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
399	UCS617	ENC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
400	UMA035	ENC	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
401	UCS539	ECE	ELECTIVE I	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	5	Elective I
402	UCS675	ECE	ELECTIVE II	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	6	Elective II
403	UCS537	ECE	ELECTIVE I	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	5	Elective I
404	UCS659	ECE	ELECTIVE II	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	6	Elective II
405	UCS542	ECE	ELECTIVE I	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	5	Elective I
406	UCS661	ECE	ELECTIVE II	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	6	Elective II
407	UCS551	ECE	ELECTIVE I	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	5	Elective I
408	UCS664	ECE	ELECTIVE II	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	6	Elective II
409	UCS547	ECE	ELECTIVE I	Edge AI & Robotics (NVIDIA Collaboration)	Edge AI & Robotics (NVIDIA Collaboration)	MAIN	5	Elective I
410	UCS668	ECE	ELECTIVE II	Edge AI & Robotics (NVIDIA Collaboration)	Edge AI & Robotics (NVIDIA Collaboration)	MAIN	6	Elective II
411	UEC646	ECE	ELECTIVE I	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	MAIN	5	Elective I
412	UEC647	ECE	ELECTIVE II	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	MAIN	6	Elective II
413	UME625	ECE	ELECTIVE III	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	MAIN	6	Elective III
414	UCS762	ECE	ELECTIVE IV	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	MAIN	7	Elective IV
415	UHU016	ECE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
416	UHU017	ECE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
417	UHU018	ECE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
418	UCS002	ECE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
419	UPH064	ECE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
420	UEN006	ECE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
421	UMA069	ECE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
422	UBT510	ECE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
423	UMA070	ECE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
424	UTD004	ECE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
425	UHU051	ECE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
426	UCS701	ECE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
427	UCS617	ECE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
428	UMA035	ECE	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
429	UCS539	EVD	ELECTIVE I	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	5	Elective I
430	UCS675	EVD	ELECTIVE II	Financial Derivative (Future First Collaboration)	Financial Derivative (Future First Collaboration)	MAIN	6	Elective II
431	UCS537	EVD	ELECTIVE I	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	5	Elective I
432	UCS659	EVD	ELECTIVE II	DevOps and Continuous Delivery (Xebia Collaboration)	DevOps and Continuous Delivery (Xebia Collaboration)	MAIN	6	Elective II
433	UCS542	EVD	ELECTIVE I	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	5	Elective I
434	UCS661	EVD	ELECTIVE II	Full Stack Development (Xebia Collaboration)	Full Stack Development (Xebia Collaboration)	MAIN	6	Elective II
435	UCS551	EVD	ELECTIVE I	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	5	Elective I
436	UCS664	EVD	ELECTIVE II	Conversational AI (NVIDIA Collaboration)	Conversational AI (NVIDIA Collaboration)	MAIN	6	Elective II
437	UCS547	EVD	ELECTIVE I	Edge AI & Robotics (NVIDIA Collaboration)	Edge AI & Robotics (NVIDIA Collaboration)	MAIN	5	Elective I
438	UCS668	EVD	ELECTIVE II	Edge AI & Robotics (NVIDIA Collaboration)	Edge AI & Robotics (NVIDIA Collaboration)	MAIN	6	Elective II
439	UEC646	EVD	ELECTIVE I	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	MAIN	5	Elective I
440	UEC647	EVD	ELECTIVE II	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	MAIN	6	Elective II
441	UME625	EVD	ELECTIVE III	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	MAIN	6	Elective III
442	UCS762	EVD	ELECTIVE IV	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	Smart Autonomous Electric Vehicle System (VOLVO Collaboration)	MAIN	7	Elective IV
443	UHU016	EVD	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
444	UHU017	EVD	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
445	UHU018	EVD	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
446	UCS002	EVD	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
447	UPH064	EVD	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
448	UEN006	EVD	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
449	UMA069	EVD	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
450	UBT510	EVD	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
451	UMA070	EVD	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
452	UTD004	EVD	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
453	UHU051	EVD	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
454	UCS701	EVD	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
455	UCS617	EVD	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
456	UMA035	EVD	GENERIC ELECTIVE	General Elective	GENERIC ELECTIVE	GENERAL	5	Generic Elective
\.


--
-- Data for Name: instructor; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.instructor (faculty_code, full_name, email, phone_no, department, role) FROM stdin;
SSB	SSB	\N	\N	Faculty	STANDARD_FACULTY
AKM	AKM	\N	\N	Faculty	STANDARD_FACULTY
RJK	RJK	\N	\N	Faculty	STANDARD_FACULTY
AB	AB	\N	\N	Faculty	STANDARD_FACULTY
AK	AK	\N	\N	Faculty	STANDARD_FACULTY
JYT	JYT	\N	\N	Faculty	STANDARD_FACULTY
VVG	VVG	\N	\N	Faculty	STANDARD_FACULTY
CAM	CAM	\N	\N	Faculty	STANDARD_FACULTY
CSED ROOM	CSED ROOM	\N	\N	Faculty	FULL_NAME
SOM	SOM	\N	\N	Faculty	STANDARD_FACULTY
GAG	GAG	\N	\N	Faculty	STANDARD_FACULTY
VVA	VVA	\N	\N	Faculty	STANDARD_FACULTY
NTP	NTP	\N	\N	Faculty	STANDARD_FACULTY
MSR	MSR	\N	\N	Faculty	STANDARD_FACULTY
SPN	SPN	\N	\N	Faculty	STANDARD_FACULTY
LAW	LAW	\N	\N	Faculty	STANDARD_FACULTY
MOM	MOM	\N	\N	Faculty	STANDARD_FACULTY
RKT/RIA-RA	RKT/RIA-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
AMK-2	AMK-2	\N	\N	Faculty	STANDARD_FACULTY
SS-1	SS-1	\N	\N	Faculty	STANDARD_FACULTY
ADH	ADH	\N	\N	Faculty	STANDARD_FACULTY
RTK	RTK	\N	\N	Faculty	STANDARD_FACULTY
AKJ	AKJ	\N	\N	Faculty	STANDARD_FACULTY
SYV	SYV	\N	\N	Faculty	STANDARD_FACULTY
DDK	DDK	\N	\N	Faculty	STANDARD_FACULTY
ALTERNATE FROM FIRST WEEK	ALTERNATE FROM FIRST WEEK	\N	\N	Faculty	FULL_NAME
PSR/SSH/NRJ/ANJ/GS/RAH/ABS-CRA/DPK-RA	PSR/SSH/NRJ/ANJ/GS/RAH/ABS-CRA/DPK-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
DND	DND	\N	\N	Faculty	STANDARD_FACULTY
ACTIVITY SPACE 2	ACTIVITY SPACE 2	\N	\N	Faculty	FULL_NAME
HAR	HAR	\N	\N	Faculty	STANDARD_FACULTY
KAR	KAR	\N	\N	Faculty	STANDARD_FACULTY
APB	APB	\N	\N	Faculty	STANDARD_FACULTY
SMR	SMR	\N	\N	Faculty	STANDARD_FACULTY
DSH	DSH	\N	\N	Faculty	STANDARD_FACULTY
RKK	RKK	\N	\N	Faculty	STANDARD_FACULTY
RR	RR	\N	\N	Faculty	STANDARD_FACULTY
ISD	ISD	\N	\N	Faculty	STANDARD_FACULTY
SCB	SCB	\N	\N	Faculty	STANDARD_FACULTY
SPT	SPT	\N	\N	Faculty	STANDARD_FACULTY
VLX	VLX	\N	\N	Faculty	STANDARD_FACULTY
PKV	PKV	\N	\N	Faculty	STANDARD_FACULTY
BJS	BJS	\N	\N	Faculty	STANDARD_FACULTY
HG	HG	\N	\N	Faculty	STANDARD_FACULTY
SDN	SDN	\N	\N	Faculty	STANDARD_FACULTY
SR	SR	\N	\N	Faculty	STANDARD_FACULTY
H221	H221	\N	\N	Faculty	STANDARD_FACULTY
B105	B105	\N	\N	Faculty	STANDARD_FACULTY
H222	H222	\N	\N	Faculty	STANDARD_FACULTY
C201	C201	\N	\N	Faculty	STANDARD_FACULTY
APC3	APC3	\N	\N	Faculty	STANDARD_FACULTY
NF2	NF2	\N	\N	Faculty	STANDARD_FACULTY
APC9	APC9	\N	\N	Faculty	STANDARD_FACULTY
NF-2	NF-2	\N	\N	Faculty	STANDARD_FACULTY
APC2	APC2	\N	\N	Faculty	STANDARD_FACULTY
APC4	APC4	\N	\N	Faculty	STANDARD_FACULTY
RF9	RF9	\N	\N	Faculty	STANDARD_FACULTY
APC5	APC5	\N	\N	Faculty	STANDARD_FACULTY
APC6	APC6	\N	\N	Faculty	STANDARD_FACULTY
?	?	\N	\N	Faculty	STANDARD_FACULTY
W	W	\N	\N	Faculty	STANDARD_FACULTY
SHOP	SHOP	\N	\N	Faculty	STANDARD_FACULTY
T105	T105	\N	\N	Faculty	STANDARD_FACULTY
LP101	LP101	\N	\N	Faculty	STANDARD_FACULTY
APC12	APC12	\N	\N	Faculty	STANDARD_FACULTY
APC10	APC10	\N	\N	Faculty	STANDARD_FACULTY
LC28	LC28	\N	\N	Faculty	STANDARD_FACULTY
LC41	LC41	\N	\N	Faculty	STANDARD_FACULTY
APC-4	APC-4	\N	\N	Faculty	STANDARD_FACULTY
LT101	LT101	\N	\N	Faculty	STANDARD_FACULTY
RF13	RF13	\N	\N	Faculty	STANDARD_FACULTY
LC24	LC24	\N	\N	Faculty	STANDARD_FACULTY
LC25	LC25	\N	\N	Faculty	STANDARD_FACULTY
LC40	LC40	\N	\N	Faculty	STANDARD_FACULTY
F102	F102	\N	\N	Faculty	STANDARD_FACULTY
RF2	RF2	\N	\N	Faculty	STANDARD_FACULTY
RF3	RF3	\N	\N	Faculty	STANDARD_FACULTY
B216	B216	\N	\N	Faculty	STANDARD_FACULTY
L101	L101	\N	\N	Faculty	STANDARD_FACULTY
RF1	RF1	\N	\N	Faculty	STANDARD_FACULTY
RF10	RF10	\N	\N	Faculty	STANDARD_FACULTY
RF-2	RF-2	\N	\N	Faculty	STANDARD_FACULTY
BSL	BSL	\N	\N	Faculty	STANDARD_FACULTY
BHL	BHL	\N	\N	Faculty	STANDARD_FACULTY
BPL	BPL	\N	\N	Faculty	STANDARD_FACULTY
LT102	LT102	\N	\N	Faculty	STANDARD_FACULTY
PF3	PF3	\N	\N	Faculty	STANDARD_FACULTY
F103	F103	\N	\N	Faculty	STANDARD_FACULTY
RF-1	RF-1	\N	\N	Faculty	STANDARD_FACULTY
RF-3	RF-3	\N	\N	Faculty	STANDARD_FACULTY
RF8	RF8	\N	\N	Faculty	STANDARD_FACULTY
APC15	APC15	\N	\N	Faculty	STANDARD_FACULTY
RF5	RF5	\N	\N	Faculty	STANDARD_FACULTY
APC7	APC7	\N	\N	Faculty	STANDARD_FACULTY
B204	B204	\N	\N	Faculty	STANDARD_FACULTY
F314	F314	\N	\N	Faculty	STANDARD_FACULTY
RF4	RF4	\N	\N	Faculty	STANDARD_FACULTY
RF6	RF6	\N	\N	Faculty	STANDARD_FACULTY
RF7	RF7	\N	\N	Faculty	STANDARD_FACULTY
F315	F315	\N	\N	Faculty	STANDARD_FACULTY
C212	C212	\N	\N	Faculty	STANDARD_FACULTY
PF2	PF2	\N	\N	Faculty	STANDARD_FACULTY
APC-6	APC-6	\N	\N	Faculty	STANDARD_FACULTY
APC-7	APC-7	\N	\N	Faculty	STANDARD_FACULTY
E308	E308	\N	\N	Faculty	STANDARD_FACULTY
E102	E102	\N	\N	Faculty	STANDARD_FACULTY
B301	B301	\N	\N	Faculty	STANDARD_FACULTY
E106	E106	\N	\N	Faculty	STANDARD_FACULTY
F208	F208	\N	\N	Faculty	STANDARD_FACULTY
F307	F307	\N	\N	Faculty	STANDARD_FACULTY
C333	C333	\N	\N	Faculty	STANDARD_FACULTY
C221	C221	\N	\N	Faculty	STANDARD_FACULTY
L408	L408	\N	\N	Faculty	STANDARD_FACULTY
L004	L004	\N	\N	Faculty	STANDARD_FACULTY
L102	L102	\N	\N	Faculty	STANDARD_FACULTY
MAN	MAN	\N	\N	Faculty	STANDARD_FACULTY
APC11	APC11	\N	\N	Faculty	STANDARD_FACULTY
B303	B303	\N	\N	Faculty	STANDARD_FACULTY
F201	F201	\N	\N	Faculty	STANDARD_FACULTY
AUTO(W121)	AUTO(W121)	\N	\N	Faculty	STANDARD_FACULTY
HT(W118A)	HT(W118A)	\N	\N	Faculty	STANDARD_FACULTY
E104	E104	\N	\N	Faculty	STANDARD_FACULTY
E101	E101	\N	\N	Faculty	STANDARD_FACULTY
SS-1 (L201)	SS-1 (L201)	\N	\N	Faculty	STANDARD_FACULTY
B305	B305	\N	\N	Faculty	STANDARD_FACULTY
B308	B308	\N	\N	Faculty	STANDARD_FACULTY
F204	F204	\N	\N	Faculty	STANDARD_FACULTY
LT301	LT301	\N	\N	Faculty	STANDARD_FACULTY
LT401	LT401	\N	\N	Faculty	STANDARD_FACULTY
LP109	LP109	\N	\N	Faculty	STANDARD_FACULTY
LP108	LP108	\N	\N	Faculty	STANDARD_FACULTY
T106	T106	\N	\N	Faculty	STANDARD_FACULTY
B309	B309	\N	\N	Faculty	STANDARD_FACULTY
RT LAB(H219A)	RT LAB(H219A)	\N	\N	Faculty	STANDARD_FACULTY
IOT(L302)	IOT(L302)	\N	\N	Faculty	STANDARD_FACULTY
ML(L009)	ML(L009)	\N	\N	Faculty	STANDARD_FACULTY
SB	SB	\N	\N	Faculty	STANDARD_FACULTY
C326	C326	\N	\N	Faculty	STANDARD_FACULTY
C202	C202	\N	\N	Faculty	STANDARD_FACULTY
L302	L302	\N	\N	Faculty	STANDARD_FACULTY
LL313	LL313	\N	\N	Faculty	STANDARD_FACULTY
VPS	VPS	\N	\N	Faculty	STANDARD_FACULTY
L002	L002	\N	\N	Faculty	STANDARD_FACULTY
L009	L009	\N	\N	Faculty	STANDARD_FACULTY
---	---	\N	\N	Faculty	STANDARD_FACULTY
L409	L409	\N	\N	Faculty	STANDARD_FACULTY
L106	L106	\N	\N	Faculty	STANDARD_FACULTY
L206	L206	\N	\N	Faculty	STANDARD_FACULTY
ANT-CRA	ANT-CRA	\N	\N	Faculty	STANDARD_FACULTY
SAK-CRA	SAK-CRA	\N	\N	Faculty	STANDARD_FACULTY
SEM-CRA	SEM-CRA	\N	\N	Faculty	STANDARD_FACULTY
SHI-RA	SHI-RA	\N	\N	Faculty	STANDARD_FACULTY
ISN-RAGUK-RA	ISN-RAGUK-RA	\N	\N	Faculty	STANDARD_FACULTY
DET	DET	\N	\N	Faculty	STANDARD_FACULTY
LT402	LT402	\N	\N	Faculty	STANDARD_FACULTY
LT302	LT302	\N	\N	Faculty	STANDARD_FACULTY
LT303	LT303	\N	\N	Faculty	STANDARD_FACULTY
LT403	LT403	\N	\N	Faculty	STANDARD_FACULTY
E107	E107	\N	\N	Faculty	STANDARD_FACULTY
E313	E313	\N	\N	Faculty	STANDARD_FACULTY
F206	F206	\N	\N	Faculty	STANDARD_FACULTY
F207	F207	\N	\N	Faculty	STANDARD_FACULTY
F109	F109	\N	\N	Faculty	STANDARD_FACULTY
F312	F312	\N	\N	Faculty	STANDARD_FACULTY
B106	B106	\N	\N	Faculty	STANDARD_FACULTY
C211	C211	\N	\N	Faculty	STANDARD_FACULTY
F302	F302	\N	\N	Faculty	STANDARD_FACULTY
F309	F309	\N	\N	Faculty	STANDARD_FACULTY
PDC(C220)	PDC(C220)	\N	\N	Faculty	STANDARD_FACULTY
E108	E108	\N	\N	Faculty	STANDARD_FACULTY
F111	F111	\N	\N	Faculty	STANDARD_FACULTY
B209	B209	\N	\N	Faculty	STANDARD_FACULTY
LP106	LP106	\N	\N	Faculty	STANDARD_FACULTY
E304	E304	\N	\N	Faculty	STANDARD_FACULTY
T101	T101	\N	\N	Faculty	STANDARD_FACULTY
E305	E305	\N	\N	Faculty	STANDARD_FACULTY
T102	T102	\N	\N	Faculty	STANDARD_FACULTY
E205	E205	\N	\N	Faculty	STANDARD_FACULTY
F105	F105	\N	\N	Faculty	STANDARD_FACULTY
CSED	CSED	\N	\N	Faculty	STANDARD_FACULTY
NF	NF	\N	\N	Faculty	STANDARD_FACULTY
E103	E103	\N	\N	Faculty	STANDARD_FACULTY
B208	B208	\N	\N	Faculty	STANDARD_FACULTY
F110	F110	\N	\N	Faculty	STANDARD_FACULTY
SEW	SEW	\N	\N	Faculty	STANDARD_FACULTY
E307	E307	\N	\N	Faculty	STANDARD_FACULTY
F11	F11	\N	\N	Faculty	STANDARD_FACULTY
F303	F303	\N	\N	Faculty	STANDARD_FACULTY
PGAS-2(L410)	PGAS-2(L410)	\N	\N	Faculty	STANDARD_FACULTY
IS-2(L409)	IS-2(L409)	\N	\N	Faculty	STANDARD_FACULTY
GA(L002)	GA(L002)	\N	\N	Faculty	STANDARD_FACULTY
B307	B307	\N	\N	Faculty	STANDARD_FACULTY
_	_	\N	\N	Faculty	STANDARD_FACULTY
L103	L103	\N	\N	Faculty	STANDARD_FACULTY
L312	L312	\N	\N	Faculty	STANDARD_FACULTY
L402	L402	\N	\N	Faculty	STANDARD_FACULTY
NRJ	NRJ	\N	\N	Faculty	STANDARD_FACULTY
RKT	RKT	\N	\N	Faculty	STANDARD_FACULTY
MAK	MAK	\N	\N	Faculty	STANDARD_FACULTY
DEP-RA	DEP-RA	\N	\N	Faculty	STANDARD_FACULTY
LE101	LE101	\N	\N	Faculty	STANDARD_FACULTY
F112	F112	\N	\N	Faculty	STANDARD_FACULTY
F304	F304	\N	\N	Faculty	STANDARD_FACULTY
E105	E105	\N	\N	Faculty	STANDARD_FACULTY
L401	L401	\N	\N	Faculty	STANDARD_FACULTY
GEK	GEK	\N	\N	Faculty	STANDARD_FACULTY
RIA-RA	RIA-RA	\N	\N	Faculty	STANDARD_FACULTY
L430	L430	\N	\N	Faculty	STANDARD_FACULTY
L105	L105	\N	\N	Faculty	STANDARD_FACULTY
L207	L207	\N	\N	Faculty	STANDARD_FACULTY
L313	L313	\N	\N	Faculty	STANDARD_FACULTY
JSK	JSK	\N	\N	Faculty	STANDARD_FACULTY
ABP	ABP	\N	\N	Faculty	STANDARD_FACULTY
YT	YT	\N	\N	Faculty	STANDARD_FACULTY
AMK2	AMK2	\N	\N	Faculty	STANDARD_FACULTY
RA5	RA5	\N	\N	Faculty	RESEARCH_ASSOCIATE
CHP	CHP	\N	\N	Faculty	STANDARD_FACULTY
PCH	PCH	\N	\N	Faculty	STANDARD_FACULTY
TA36	TA36	\N	\N	Faculty	TEACHING_ASSISTANT
TA5	TA5	\N	\N	Faculty	TEACHING_ASSISTANT
AJK	AJK	\N	\N	Faculty	STANDARD_FACULTY
TA7	TA7	\N	\N	Faculty	TEACHING_ASSISTANT
TA8	TA8	\N	\N	Faculty	TEACHING_ASSISTANT
AAR	AAR	\N	\N	Faculty	STANDARD_FACULTY
TA25	TA25	\N	\N	Faculty	TEACHING_ASSISTANT
TA9	TA9	\N	\N	Faculty	TEACHING_ASSISTANT
TA3	TA3	\N	\N	Faculty	TEACHING_ASSISTANT
TA31	TA31	\N	\N	Faculty	TEACHING_ASSISTANT
HDJ	HDJ	\N	\N	Faculty	STANDARD_FACULTY
TA2	TA2	\N	\N	Faculty	TEACHING_ASSISTANT
TA14	TA14	\N	\N	Faculty	TEACHING_ASSISTANT
TA13	TA13	\N	\N	Faculty	TEACHING_ASSISTANT
TA19	TA19	\N	\N	Faculty	TEACHING_ASSISTANT
ISS-RA	ISS-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
TA17	TA17	\N	\N	Faculty	TEACHING_ASSISTANT
TA29	TA29	\N	\N	Faculty	TEACHING_ASSISTANT
MNK-RA	MNK-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
SUJ	SUJ	\N	\N	Faculty	STANDARD_FACULTY
BDK-RA	BDK-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
EF	EF	\N	\N	Faculty	STANDARD_FACULTY
SPNP	SPNP	\N	\N	Faculty	STANDARD_FACULTY
SDV	SDV	\N	\N	Faculty	STANDARD_FACULTY
PUL	PUL	\N	\N	Faculty	STANDARD_FACULTY
TRN	TRN	\N	\N	Faculty	STANDARD_FACULTY
RA7	RA7	\N	\N	Faculty	RESEARCH_ASSOCIATE
KBJ	KBJ	\N	\N	Faculty	STANDARD_FACULTY
AMR	AMR	\N	\N	Faculty	STANDARD_FACULTY
SUM	SUM	\N	\N	Faculty	STANDARD_FACULTY
SMA	SMA	\N	\N	Faculty	STANDARD_FACULTY
RKU	RKU	\N	\N	Faculty	STANDARD_FACULTY
PA	PA	\N	\N	Faculty	STANDARD_FACULTY
RA1	RA1	\N	\N	Faculty	RESEARCH_ASSOCIATE
TA12	TA12	\N	\N	Faculty	TEACHING_ASSISTANT
SVG	SVG	\N	\N	Faculty	STANDARD_FACULTY
TA6	TA6	\N	\N	Faculty	TEACHING_ASSISTANT
RAK	RAK	\N	\N	Faculty	STANDARD_FACULTY
ANU	ANU	\N	\N	Faculty	STANDARD_FACULTY
TA38	TA38	\N	\N	Faculty	TEACHING_ASSISTANT
TA44	TA44	\N	\N	Faculty	TEACHING_ASSISTANT
TA20	TA20	\N	\N	Faculty	TEACHING_ASSISTANT
TA33	TA33	\N	\N	Faculty	TEACHING_ASSISTANT
MNK	MNK	\N	\N	Faculty	STANDARD_FACULTY
SNA	SNA	\N	\N	Faculty	STANDARD_FACULTY
DG	DG	\N	\N	Faculty	STANDARD_FACULTY
TA32	TA32	\N	\N	Faculty	TEACHING_ASSISTANT
MG	MG	\N	\N	Faculty	STANDARD_FACULTY
MRP	MRP	\N	\N	Faculty	STANDARD_FACULTY
KPU	KPU	\N	\N	Faculty	STANDARD_FACULTY
SBA	SBA	\N	\N	Faculty	STANDARD_FACULTY
PV	PV	\N	\N	Faculty	STANDARD_FACULTY
KNK-RA	KNK-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
RCH-RA	RCH-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
MBD	MBD	\N	\N	Faculty	STANDARD_FACULTY
VKS	VKS	\N	\N	Faculty	STANDARD_FACULTY
HRS	HRS	\N	\N	Faculty	STANDARD_FACULTY
SND	SND	\N	\N	Faculty	STANDARD_FACULTY
SNS	SNS	\N	\N	Faculty	STANDARD_FACULTY
RKD	RKD	\N	\N	Faculty	STANDARD_FACULTY
SS	SS	\N	\N	Faculty	STANDARD_FACULTY
VAA	VAA	\N	\N	Faculty	STANDARD_FACULTY
MUK	MUK	\N	\N	Faculty	STANDARD_FACULTY
PAW	PAW	\N	\N	Faculty	STANDARD_FACULTY
SJ	SJ	\N	\N	Faculty	STANDARD_FACULTY
TA11	TA11	\N	\N	Faculty	TEACHING_ASSISTANT
ANK	ANK	\N	\N	Faculty	STANDARD_FACULTY
JAS	JAS	\N	\N	Faculty	STANDARD_FACULTY
ISH-RA	ISH-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
BM	BM	\N	\N	Faculty	STANDARD_FACULTY
MNC	MNC	\N	\N	Faculty	STANDARD_FACULTY
TA24	TA24	\N	\N	Faculty	TEACHING_ASSISTANT
NIN	NIN	\N	\N	Faculty	STANDARD_FACULTY
SMC	SMC	\N	\N	Faculty	STANDARD_FACULTY
MFD	MFD	\N	\N	Faculty	STANDARD_FACULTY
TA4	TA4	\N	\N	Faculty	TEACHING_ASSISTANT
TA51	TA51	\N	\N	Faculty	TEACHING_ASSISTANT
PBK	PBK	\N	\N	Faculty	STANDARD_FACULTY
TA16	TA16	\N	\N	Faculty	TEACHING_ASSISTANT
TA15	TA15	\N	\N	Faculty	TEACHING_ASSISTANT
UKS	UKS	\N	\N	Faculty	STANDARD_FACULTY
TA40	TA40	\N	\N	Faculty	TEACHING_ASSISTANT
TA21	TA21	\N	\N	Faculty	TEACHING_ASSISTANT
TA22	TA22	\N	\N	Faculty	TEACHING_ASSISTANT
VBH-RA	VBH-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
DAV	DAV	\N	\N	Faculty	STANDARD_FACULTY
VT	VT	\N	\N	Faculty	STANDARD_FACULTY
MBK	MBK	\N	\N	Faculty	STANDARD_FACULTY
ANJ	ANJ	\N	\N	Faculty	STANDARD_FACULTY
TA30	TA30	\N	\N	Faculty	TEACHING_ASSISTANT
KVT	KVT	\N	\N	Faculty	STANDARD_FACULTY
TA18	TA18	\N	\N	Faculty	TEACHING_ASSISTANT
TA46	TA46	\N	\N	Faculty	TEACHING_ASSISTANT
KVT-RA	KVT-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
MIL	MIL	\N	\N	Faculty	STANDARD_FACULTY
BG	BG	\N	\N	Faculty	STANDARD_FACULTY
SHT	SHT	\N	\N	Faculty	STANDARD_FACULTY
TA23	TA23	\N	\N	Faculty	TEACHING_ASSISTANT
SKS	SKS	\N	\N	Faculty	STANDARD_FACULTY
PK	PK	\N	\N	Faculty	STANDARD_FACULTY
TA35	TA35	\N	\N	Faculty	TEACHING_ASSISTANT
GUS	GUS	\N	\N	Faculty	STANDARD_FACULTY
TA27	TA27	\N	\N	Faculty	TEACHING_ASSISTANT
DKS	DKS	\N	\N	Faculty	STANDARD_FACULTY
RBD	RBD	\N	\N	Faculty	STANDARD_FACULTY
NDS	NDS	\N	\N	Faculty	STANDARD_FACULTY
AKP	AKP	\N	\N	Faculty	STANDARD_FACULTY
SAL	SAL	\N	\N	Faculty	STANDARD_FACULTY
SPK	SPK	\N	\N	Faculty	STANDARD_FACULTY
PWS	PWS	\N	\N	Faculty	STANDARD_FACULTY
AMT	AMT	\N	\N	Faculty	STANDARD_FACULTY
DPS	DPS	\N	\N	Faculty	STANDARD_FACULTY
SOJ	SOJ	\N	\N	Faculty	STANDARD_FACULTY
RKY	RKY	\N	\N	Faculty	STANDARD_FACULTY
MJS	MJS	\N	\N	Faculty	STANDARD_FACULTY
AVS	AVS	\N	\N	Faculty	STANDARD_FACULTY
DS	DS	\N	\N	Faculty	STANDARD_FACULTY
JAT	JAT	\N	\N	Faculty	STANDARD_FACULTY
TA10	TA10	\N	\N	Faculty	TEACHING_ASSISTANT
DLP	DLP	\N	\N	Faculty	STANDARD_FACULTY
VK	VK	\N	\N	Faculty	STANDARD_FACULTY
SBH	SBH	\N	\N	Faculty	STANDARD_FACULTY
RKR	RKR	\N	\N	Faculty	STANDARD_FACULTY
NSD	NSD	\N	\N	Faculty	STANDARD_FACULTY
SBJ	SBJ	\N	\N	Faculty	STANDARD_FACULTY
MNP	MNP	\N	\N	Faculty	STANDARD_FACULTY
DAS	DAS	\N	\N	Faculty	STANDARD_FACULTY
YK	YK	\N	\N	Faculty	STANDARD_FACULTY
TA26	TA26	\N	\N	Faculty	TEACHING_ASSISTANT
MKS	MKS	\N	\N	Faculty	STANDARD_FACULTY
MND	MND	\N	\N	Faculty	STANDARD_FACULTY
ALU	ALU	\N	\N	Faculty	STANDARD_FACULTY
SAK	SAK	\N	\N	Faculty	STANDARD_FACULTY
SNL	SNL	\N	\N	Faculty	STANDARD_FACULTY
ROK	ROK	\N	\N	Faculty	STANDARD_FACULTY
SHS	SHS	\N	\N	Faculty	STANDARD_FACULTY
SDT	SDT	\N	\N	Faculty	STANDARD_FACULTY
NK	NK	\N	\N	Faculty	STANDARD_FACULTY
PPS	PPS	\N	\N	Faculty	STANDARD_FACULTY
TKR	TKR	\N	\N	Faculty	STANDARD_FACULTY
TA28	TA28	\N	\N	Faculty	TEACHING_ASSISTANT
HJS	HJS	\N	\N	Faculty	STANDARD_FACULTY
SCS	SCS	\N	\N	Faculty	STANDARD_FACULTY
VVK	VVK	\N	\N	Faculty	STANDARD_FACULTY
PTK	PTK	\N	\N	Faculty	STANDARD_FACULTY
VRN-CRA	VRN-CRA	\N	\N	Faculty	RESEARCH_ASSOCIATE
HYT-RA	HYT-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
HRM-RA	HRM-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
ISR-RA	ISR-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
YSH-RA	YSH-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
ASN	ASN	\N	\N	Faculty	STANDARD_FACULTY
RKS	RKS	\N	\N	Faculty	STANDARD_FACULTY
AJD	AJD	\N	\N	Faculty	STANDARD_FACULTY
KRK-RA	KRK-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
ASK	ASK	\N	\N	Faculty	STANDARD_FACULTY
JOT	JOT	\N	\N	Faculty	STANDARD_FACULTY
ASL	ASL	\N	\N	Faculty	STANDARD_FACULTY
AMJ	AMJ	\N	\N	Faculty	STANDARD_FACULTY
SHD	SHD	\N	\N	Faculty	STANDARD_FACULTY
VBH	VBH	\N	\N	Faculty	STANDARD_FACULTY
NDH	NDH	\N	\N	Faculty	STANDARD_FACULTY
PRC-RA	PRC-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
VIBHUTI SH	VIBHUTI SH	\N	\N	Faculty	FULL_NAME
VBJ	VBJ	\N	\N	Faculty	STANDARD_FACULTY
RA6	RA6	\N	\N	Faculty	RESEARCH_ASSOCIATE
MDP-RA	MDP-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
ANK-RA	ANK-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
SPS	SPS	\N	\N	Faculty	STANDARD_FACULTY
KAPIL TOMA	KAPIL TOMA	\N	\N	Faculty	FULL_NAME
KAP	KAP	\N	\N	Faculty	STANDARD_FACULTY
RAH	RAH	\N	\N	Faculty	STANDARD_FACULTY
VG	VG	\N	\N	Faculty	STANDARD_FACULTY
DKA-RA	DKA-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
VKH	VKH	\N	\N	Faculty	STANDARD_FACULTY
DBM	DBM	\N	\N	Faculty	STANDARD_FACULTY
DBD	DBD	\N	\N	Faculty	STANDARD_FACULTY
SGK	SGK	\N	\N	Faculty	STANDARD_FACULTY
HH	HH	\N	\N	Faculty	STANDARD_FACULTY
MKB	MKB	\N	\N	Faculty	STANDARD_FACULTY
OVQ	OVQ	\N	\N	Faculty	STANDARD_FACULTY
HSC	HSC	\N	\N	Faculty	STANDARD_FACULTY
SCH	SCH	\N	\N	Faculty	STANDARD_FACULTY
TPK	TPK	\N	\N	Faculty	STANDARD_FACULTY
NB	NB	\N	\N	Faculty	STANDARD_FACULTY
SHR	SHR	\N	\N	Faculty	STANDARD_FACULTY
NS	NS	\N	\N	Faculty	STANDARD_FACULTY
JPK	JPK	\N	\N	Faculty	STANDARD_FACULTY
HPB	HPB	\N	\N	Faculty	STANDARD_FACULTY
VP	VP	\N	\N	Faculty	STANDARD_FACULTY
BCM	BCM	\N	\N	Faculty	STANDARD_FACULTY
RKG	RKG	\N	\N	Faculty	STANDARD_FACULTY
BNC	BNC	\N	\N	Faculty	STANDARD_FACULTY
NEN	NEN	\N	\N	Faculty	STANDARD_FACULTY
SJK	SJK	\N	\N	Faculty	STANDARD_FACULTY
SJS	SJS	\N	\N	Faculty	STANDARD_FACULTY
SHG	SHG	\N	\N	Faculty	STANDARD_FACULTY
AKU	AKU	\N	\N	Faculty	STANDARD_FACULTY
VIN	VIN	\N	\N	Faculty	STANDARD_FACULTY
RIR	RIR	\N	\N	Faculty	STANDARD_FACULTY
ASM	ASM	\N	\N	Faculty	STANDARD_FACULTY
GYT-RA	GYT-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
GUK-RA	GUK-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
TA1	TA1	\N	\N	Faculty	TEACHING_ASSISTANT
SNH-RA	SNH-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
VSH	VSH	\N	\N	Faculty	STANDARD_FACULTY
SHU-RA	SHU-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
KL	KL	\N	\N	Faculty	STANDARD_FACULTY
CHK-RA	CHK-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
RVK	RVK	\N	\N	Faculty	STANDARD_FACULTY
JHB	JHB	\N	\N	Faculty	STANDARD_FACULTY
GVR	GVR	\N	\N	Faculty	STANDARD_FACULTY
ABN-RA	ABN-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
APS	APS	\N	\N	Faculty	STANDARD_FACULTY
DKJ	DKJ	\N	\N	Faculty	STANDARD_FACULTY
PRO	PRO	\N	\N	Faculty	STANDARD_FACULTY
AAD	AAD	\N	\N	Faculty	STANDARD_FACULTY
VSL	VSL	\N	\N	Faculty	STANDARD_FACULTY
VAP	VAP	\N	\N	Faculty	STANDARD_FACULTY
SES	SES	\N	\N	Faculty	STANDARD_FACULTY
SHI	SHI	\N	\N	Faculty	STANDARD_FACULTY
YAD-RA	YAD-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
MDY-RA	MDY-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
SNL-RA	SNL-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
SSM	SSM	\N	\N	Faculty	STANDARD_FACULTY
SFL-RA	SFL-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
MH	MH	\N	\N	Faculty	STANDARD_FACULTY
JDN	JDN	\N	\N	Faculty	STANDARD_FACULTY
SUD	SUD	\N	\N	Faculty	STANDARD_FACULTY
NG	NG	\N	\N	Faculty	STANDARD_FACULTY
BAN-RA	BAN-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
FM	FM	\N	\N	Faculty	STANDARD_FACULTY
ADT	ADT	\N	\N	Faculty	STANDARD_FACULTY
GAS	GAS	\N	\N	Faculty	STANDARD_FACULTY
AA	AA	\N	\N	Faculty	STANDARD_FACULTY
NAD-RA	NAD-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
SRR	SRR	\N	\N	Faculty	STANDARD_FACULTY
APH	APH	\N	\N	Faculty	STANDARD_FACULTY
MDM	MDM	\N	\N	Faculty	STANDARD_FACULTY
NNA	NNA	\N	\N	Faculty	STANDARD_FACULTY
MAL-RA	MAL-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
RMT	RMT	\N	\N	Faculty	STANDARD_FACULTY
SIK	SIK	\N	\N	Faculty	STANDARD_FACULTY
PKC	PKC	\N	\N	Faculty	STANDARD_FACULTY
PTK-RA	PTK-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
PKV-RA	PKV-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
TBH	TBH	\N	\N	Faculty	STANDARD_FACULTY
GTS	GTS	\N	\N	Faculty	STANDARD_FACULTY
BHU	BHU	\N	\N	Faculty	STANDARD_FACULTY
SUB	SUB	\N	\N	Faculty	STANDARD_FACULTY
HAS	HAS	\N	\N	Faculty	STANDARD_FACULTY
AMG	AMG	\N	\N	Faculty	STANDARD_FACULTY
NAA	NAA	\N	\N	Faculty	STANDARD_FACULTY
SDS	SDS	\N	\N	Faculty	STANDARD_FACULTY
ABD	ABD	\N	\N	Faculty	STANDARD_FACULTY
NEG	NEG	\N	\N	Faculty	STANDARD_FACULTY
MER	MER	\N	\N	Faculty	STANDARD_FACULTY
LVD	LVD	\N	\N	Faculty	STANDARD_FACULTY
MJU	MJU	\N	\N	Faculty	STANDARD_FACULTY
YSH	YSH	\N	\N	Faculty	STANDARD_FACULTY
GDS	GDS	\N	\N	Faculty	STANDARD_FACULTY
YAD	YAD	\N	\N	Faculty	STANDARD_FACULTY
SURABHI SH	SURABHI SH	\N	\N	Faculty	FULL_NAME
SAM	SAM	\N	\N	Faculty	STANDARD_FACULTY
SK	SK	\N	\N	Faculty	STANDARD_FACULTY
SPP	SPP	\N	\N	Faculty	STANDARD_FACULTY
MADHU YADA	MADHU YADA	\N	\N	Faculty	FULL_NAME
VPR	VPR	\N	\N	Faculty	STANDARD_FACULTY
SSK	SSK	\N	\N	Faculty	STANDARD_FACULTY
KKH	KKH	\N	\N	Faculty	STANDARD_FACULTY
JSR-CRA	JSR-CRA	\N	\N	Faculty	RESEARCH_ASSOCIATE
RHL	RHL	\N	\N	Faculty	STANDARD_FACULTY
TA	TA	\N	\N	Faculty	STANDARD_FACULTY
PKN	PKN	\N	\N	Faculty	STANDARD_FACULTY
PKV-CRA	PKV-CRA	\N	\N	Faculty	RESEARCH_ASSOCIATE
DEM	DEM	\N	\N	Faculty	STANDARD_FACULTY
HSP	HSP	\N	\N	Faculty	STANDARD_FACULTY
SHV	SHV	\N	\N	Faculty	STANDARD_FACULTY
RAJ	RAJ	\N	\N	Faculty	STANDARD_FACULTY
JHS-RA	JHS-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
SUG	SUG	\N	\N	Faculty	STANDARD_FACULTY
RJD	RJD	\N	\N	Faculty	STANDARD_FACULTY
TV	TV	\N	\N	Faculty	STANDARD_FACULTY
ST	ST	\N	\N	Faculty	STANDARD_FACULTY
KUS	KUS	\N	\N	Faculty	STANDARD_FACULTY
AS	AS	\N	\N	Faculty	STANDARD_FACULTY
MB	MB	\N	\N	Faculty	STANDARD_FACULTY
VJ	VJ	\N	\N	Faculty	STANDARD_FACULTY
GPK	GPK	\N	\N	Faculty	STANDARD_FACULTY
SV	SV	\N	\N	Faculty	STANDARD_FACULTY
SP	SP	\N	\N	Faculty	STANDARD_FACULTY
ARN	ARN	\N	\N	Faculty	STANDARD_FACULTY
OPP	OPP	\N	\N	Faculty	STANDARD_FACULTY
ASO	ASO	\N	\N	Faculty	STANDARD_FACULTY
ALK	ALK	\N	\N	Faculty	STANDARD_FACULTY
RJS	RJS	\N	\N	Faculty	STANDARD_FACULTY
KAS	KAS	\N	\N	Faculty	STANDARD_FACULTY
MDL	MDL	\N	\N	Faculty	STANDARD_FACULTY
AMK1	AMK1	\N	\N	Faculty	STANDARD_FACULTY
SAS-RA	SAS-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
VS	VS	\N	\N	Faculty	STANDARD_FACULTY
RCH	RCH	\N	\N	Faculty	STANDARD_FACULTY
AKV	AKV	\N	\N	Faculty	STANDARD_FACULTY
AMK-1	AMK-1	\N	\N	Faculty	STANDARD_FACULTY
GK	GK	\N	\N	Faculty	STANDARD_FACULTY
AM	AM	\N	\N	Faculty	STANDARD_FACULTY
KKG	KKG	\N	\N	Faculty	STANDARD_FACULTY
RA8	RA8	\N	\N	Faculty	RESEARCH_ASSOCIATE
MIS	MIS	\N	\N	Faculty	STANDARD_FACULTY
PN	PN	\N	\N	Faculty	STANDARD_FACULTY
TSP	TSP	\N	\N	Faculty	STANDARD_FACULTY
AKA	AKA	\N	\N	Faculty	STANDARD_FACULTY
DGS	DGS	\N	\N	Faculty	STANDARD_FACULTY
CDM	CDM	\N	\N	Faculty	STANDARD_FACULTY
MKR	MKR	\N	\N	Faculty	STANDARD_FACULTY
SMV	SMV	\N	\N	Faculty	STANDARD_FACULTY
ANS	ANS	\N	\N	Faculty	STANDARD_FACULTY
KUA-RA	KUA-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
ARP	ARP	\N	\N	Faculty	STANDARD_FACULTY
SUK	SUK	\N	\N	Faculty	STANDARD_FACULTY
DKR	DKR	\N	\N	Faculty	STANDARD_FACULTY
MKA	MKA	\N	\N	Faculty	STANDARD_FACULTY
AKC	AKC	\N	\N	Faculty	STANDARD_FACULTY
SMD	SMD	\N	\N	Faculty	STANDARD_FACULTY
ISN-RA	ISN-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
ABH-RA	ABH-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
JTK	JTK	\N	\N	Faculty	STANDARD_FACULTY
JPR	JPR	\N	\N	Faculty	STANDARD_FACULTY
SSD	SSD	\N	\N	Faculty	STANDARD_FACULTY
RAW	RAW	\N	\N	Faculty	STANDARD_FACULTY
RAR	RAR	\N	\N	Faculty	STANDARD_FACULTY
JS	JS	\N	\N	Faculty	STANDARD_FACULTY
SNP	SNP	\N	\N	Faculty	STANDARD_FACULTY
KV	KV	\N	\N	Faculty	STANDARD_FACULTY
MDS	MDS	\N	\N	Faculty	STANDARD_FACULTY
RSJ	RSJ	\N	\N	Faculty	STANDARD_FACULTY
MKD	MKD	\N	\N	Faculty	STANDARD_FACULTY
PCY	PCY	\N	\N	Faculty	STANDARD_FACULTY
HPS	HPS	\N	\N	Faculty	STANDARD_FACULTY
SUTK	SUTK	\N	\N	Faculty	STANDARD_FACULTY
TN	TN	\N	\N	Faculty	STANDARD_FACULTY
TA37	TA37	\N	\N	Faculty	TEACHING_ASSISTANT
SFL	SFL	\N	\N	Faculty	STANDARD_FACULTY
GGS	GGS	\N	\N	Faculty	STANDARD_FACULTY
MAA	MAA	\N	\N	Faculty	STANDARD_FACULTY
GB	GB	\N	\N	Faculty	STANDARD_FACULTY
KRC	KRC	\N	\N	Faculty	STANDARD_FACULTY
DMG	DMG	\N	\N	Faculty	STANDARD_FACULTY
PJS	PJS	\N	\N	Faculty	STANDARD_FACULTY
PNK	PNK	\N	\N	Faculty	STANDARD_FACULTY
SAN-RA	SAN-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
HDK-RA	HDK-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
ANU-RA	ANU-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
JEE-RA	JEE-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
ROS	ROS	\N	\N	Faculty	STANDARD_FACULTY
ASA	ASA	\N	\N	Faculty	STANDARD_FACULTY
ASG	ASG	\N	\N	Faculty	STANDARD_FACULTY
DM	DM	\N	\N	Faculty	STANDARD_FACULTY
BB	BB	\N	\N	Faculty	STANDARD_FACULTY
RBB	RBB	\N	\N	Faculty	STANDARD_FACULTY
HS	HS	\N	\N	Faculty	STANDARD_FACULTY
RP	RP	\N	\N	Faculty	STANDARD_FACULTY
TNC	TNC	\N	\N	Faculty	STANDARD_FACULTY
RM	RM	\N	\N	Faculty	STANDARD_FACULTY
PMS	PMS	\N	\N	Faculty	STANDARD_FACULTY
SKA	SKA	\N	\N	Faculty	STANDARD_FACULTY
RGU	RGU	\N	\N	Faculty	STANDARD_FACULTY
AC	AC	\N	\N	Faculty	STANDARD_FACULTY
CS	CS	\N	\N	Faculty	STANDARD_FACULTY
SC	SC	\N	\N	Faculty	STANDARD_FACULTY
APR	APR	\N	\N	Faculty	STANDARD_FACULTY
DNR	DNR	\N	\N	Faculty	STANDARD_FACULTY
NKW	NKW	\N	\N	Faculty	STANDARD_FACULTY
PPB	PPB	\N	\N	Faculty	STANDARD_FACULTY
MT	MT	\N	\N	Faculty	STANDARD_FACULTY
ALK-RA	ALK-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
ABK	ABK	\N	\N	Faculty	STANDARD_FACULTY
KAK-RA	KAK-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
PRM-RA	PRM-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
ASB	ASB	\N	\N	Faculty	STANDARD_FACULTY
NIS	NIS	\N	\N	Faculty	STANDARD_FACULTY
PRK-RA	PRK-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
KML-RA	KML-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
CHC-RA	CHC-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
DEG-RA	DEG-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
SHM-RA	SHM-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
RTS	RTS	\N	\N	Faculty	STANDARD_FACULTY
SAU	SAU	\N	\N	Faculty	STANDARD_FACULTY
SKH-RA	SKH-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
TAG	TAG	\N	\N	Faculty	STANDARD_FACULTY
AKN-RA	AKN-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
AKS-RA	AKS-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
JBD	JBD	\N	\N	Faculty	STANDARD_FACULTY
KNP-RA	KNP-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
ANP	ANP	\N	\N	Faculty	STANDARD_FACULTY
AMR-RA	AMR-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
DIM-RA	DIM-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
SKK	SKK	\N	\N	Faculty	STANDARD_FACULTY
MCL	MCL	\N	\N	Faculty	STANDARD_FACULTY
CHN	CHN	\N	\N	Faculty	STANDARD_FACULTY
KPR	KPR	\N	\N	Faculty	STANDARD_FACULTY
SOR	SOR	\N	\N	Faculty	STANDARD_FACULTY
KAG-RA	KAG-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
MHK	MHK	\N	\N	Faculty	STANDARD_FACULTY
VJY	VJY	\N	\N	Faculty	STANDARD_FACULTY
GAU-RA	GAU-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
NIK-RA	NIK-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
SHW-RA	SHW-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
YAS	YAS	\N	\N	Faculty	STANDARD_FACULTY
ARU-RA	ARU-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
ABK-RA	ABK-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
JAB	JAB	\N	\N	Faculty	STANDARD_FACULTY
ASH	ASH	\N	\N	Faculty	STANDARD_FACULTY
NIT-RA	NIT-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
DAM-RA	DAM-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
MNV-RA	MNV-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
SHK-RA	SHK-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
KRT-TA	KRT-TA	\N	\N	Faculty	RESEARCH_ASSOCIATE
SUR	SUR	\N	\N	Faculty	STANDARD_FACULTY
NRD-RA	NRD-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
MNV	MNV	\N	\N	Faculty	STANDARD_FACULTY
RGB	RGB	\N	\N	Faculty	STANDARD_FACULTY
HJS-RA	HJS-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
ABY-RA	ABY-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
GS	GS	\N	\N	Faculty	STANDARD_FACULTY
MNS	MNS	\N	\N	Faculty	STANDARD_FACULTY
RTA-RA	RTA-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
SND-RA	SND-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
NRA-RA	NRA-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
APK-RA	APK-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
KML	KML	\N	\N	Faculty	STANDARD_FACULTY
DPK-RA	DPK-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
AMY-RA	AMY-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
AMO	AMO	\N	\N	Faculty	STANDARD_FACULTY
JSC-RA	JSC-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
ANY-RA	ANY-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
MMK	MMK	\N	\N	Faculty	STANDARD_FACULTY
ARUA-RA	ARUA-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
NDK-RA	NDK-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
HSS	HSS	\N	\N	Faculty	STANDARD_FACULTY
AKS	AKS	\N	\N	Faculty	STANDARD_FACULTY
AKK	AKK	\N	\N	Faculty	STANDARD_FACULTY
KBS	KBS	\N	\N	Faculty	STANDARD_FACULTY
DN	DN	\N	\N	Faculty	STANDARD_FACULTY
SUS	SUS	\N	\N	Faculty	STANDARD_FACULTY
HVR	HVR	\N	\N	Faculty	STANDARD_FACULTY
LKB	LKB	\N	\N	Faculty	STANDARD_FACULTY
NJ	NJ	\N	\N	Faculty	STANDARD_FACULTY
RAA	RAA	\N	\N	Faculty	STANDARD_FACULTY
SKR	SKR	\N	\N	Faculty	STANDARD_FACULTY
SNJ	SNJ	\N	\N	Faculty	STANDARD_FACULTY
SAH	SAH	\N	\N	Faculty	STANDARD_FACULTY
ADG	ADG	\N	\N	Faculty	STANDARD_FACULTY
NJS	NJS	\N	\N	Faculty	STANDARD_FACULTY
RA	RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
RPN	RPN	\N	\N	Faculty	STANDARD_FACULTY
SKJ	SKJ	\N	\N	Faculty	STANDARD_FACULTY
DPM	DPM	\N	\N	Faculty	STANDARD_FACULTY
SG	SG	\N	\N	Faculty	STANDARD_FACULTY
AUS	AUS	\N	\N	Faculty	STANDARD_FACULTY
RU	RU	\N	\N	Faculty	STANDARD_FACULTY
GTJ	GTJ	\N	\N	Faculty	STANDARD_FACULTY
DVG	DVG	\N	\N	Faculty	STANDARD_FACULTY
VKM	VKM	\N	\N	Faculty	STANDARD_FACULTY
MA	MA	\N	\N	Faculty	STANDARD_FACULTY
SNK	SNK	\N	\N	Faculty	STANDARD_FACULTY
AMK	AMK	\N	\N	Faculty	STANDARD_FACULTY
SVS	SVS	\N	\N	Faculty	STANDARD_FACULTY
APC	APC	\N	\N	Faculty	STANDARD_FACULTY
SVK	SVK	\N	\N	Faculty	STANDARD_FACULTY
DK	DK	\N	\N	Faculty	STANDARD_FACULTY
HLB	HLB	\N	\N	Faculty	STANDARD_FACULTY
PKW	PKW	\N	\N	Faculty	STANDARD_FACULTY
STG	STG	\N	\N	Faculty	STANDARD_FACULTY
SKH	SKH	\N	\N	Faculty	STANDARD_FACULTY
SAS-R	SAS-R	\N	\N	Faculty	RESEARCH_ASSOCIATE
RPS	RPS	\N	\N	Faculty	STANDARD_FACULTY
SAS	SAS	\N	\N	Faculty	STANDARD_FACULTY
SKM	SKM	\N	\N	Faculty	STANDARD_FACULTY
SSH	SSH	\N	\N	Faculty	STANDARD_FACULTY
SWT	SWT	\N	\N	Faculty	STANDARD_FACULTY
JM	JM	\N	\N	Faculty	STANDARD_FACULTY
SMG	SMG	\N	\N	Faculty	STANDARD_FACULTY
IC	IC	\N	\N	Faculty	STANDARD_FACULTY
GUS-RA	GUS-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
ARS-RA	ARS-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
REG-RA	REG-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
RSD-RA	RSD-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
NKA	NKA	\N	\N	Faculty	STANDARD_FACULTY
AAS	AAS	\N	\N	Faculty	STANDARD_FACULTY
KUC	KUC	\N	\N	Faculty	STANDARD_FACULTY
SHB	SHB	\N	\N	Faculty	STANDARD_FACULTY
PSR	PSR	\N	\N	Faculty	STANDARD_FACULTY
RUB	RUB	\N	\N	Faculty	STANDARD_FACULTY
LKAR	LKAR	\N	\N	Faculty	STANDARD_FACULTY
RFG-RA	RFG-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
RSK	RSK	\N	\N	Faculty	STANDARD_FACULTY
KSS	KSS	\N	\N	Faculty	STANDARD_FACULTY
RS	RS	\N	\N	Faculty	STANDARD_FACULTY
JPT	JPT	\N	\N	Faculty	STANDARD_FACULTY
VDS	VDS	\N	\N	Faculty	STANDARD_FACULTY
SHI-CRA	SHI-CRA	\N	\N	Faculty	RESEARCH_ASSOCIATE
HMK	HMK	\N	\N	Faculty	STANDARD_FACULTY
ABS-CRA	ABS-CRA	\N	\N	Faculty	RESEARCH_ASSOCIATE
TKB	TKB	\N	\N	Faculty	STANDARD_FACULTY
HMG	HMG	\N	\N	Faculty	STANDARD_FACULTY
SAT	SAT	\N	\N	Faculty	STANDARD_FACULTY
ABP-RA	ABP-RA	\N	\N	Faculty	RESEARCH_ASSOCIATE
\.


--
-- Data for Name: lecture_group; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.lecture_group (group_id, year, branch) FROM stdin;
1A1	1	GROUP A
1A2	1	GROUP A
1A3	1	GROUP A
1A4	1	GROUP A
1A5	1	GROUP A
1A6	1	GROUP A
1A7	1	GROUP A
1A8	1	GROUP A
1A9	1	GROUP A
1C1	1	COE
1B1	1	GROUP B
1B2	1	GROUP B
1B3	1	GROUP B
1B4	1	GROUP B
1B5	1	GROUP B
1B6	1	GROUP B
1B7	1	GROUP B
1B8	1	GROUP B
1B9	1	GROUP B
1G1	1	BT
1J1	1	BME
1R1	1	COBS
1D1	1	ELE
2E1	2	EIC
2D1	2	ELE
2S1	2	EEC
2H1	2	MEE
2H2	2	MEE
2I1	2	MEC
2A1	2	CHE
2G1	2	BT
2J1	2	BME
2U1	2	CCA
2B1	2	CIE
2F1	2	ECE
2F2	2	ECE
2F3	2	ECE
2V1	2	EVD
2O1	2	ENC
2O2	2	ENC
2O3	2	ENC
2C1	2	COE
2C2	2	COE
2C3	2	COE
2C4	2	COE
2C5	2	COE
2C6	2	COE
2C7	2	COE
2C8	2	COE
2Q1	2	COPC
2Q2	2	COPC
2Q3	2	COPC
2R1	2	COBS
3E1	3	EIC
3D1	3	ELE
3H1	3	MEE
3H2	3	MEE
3I1	3	MEC
3W1	3	MEC
3A1	3	CHE
3G1	3	BT
3B1	3	CIE
3U1	3	CCA
3S1	3	EEC
3J1	3	BME
3R1	3	COBS
3O1	3	ENC
3O2	3	ENC
3O3	3	ENC
1X1	1	AIML
1X2	1	AIML
2X1	2	AIML
2X2	2	AIML
3F1	3	ECE
3F2	3	ECE
3F3	3	ECE
3V1	3	EVD
3C1	3	COE
3C2	3	COE
3C3	3	COE
3C4	3	COE
3C5	3	COE
3C6	3	COE
3C7	3	COE
3Q1	3	COPC
3Q2	3	COPC
3Q3	3	COPC
LEET	3	COPC
4E1	4	EIC
4D1	4	ELE
4S1	4	EEC
4J1	4	BME
4U1	4	CCA
4H1	4	MEE
4H2	4	MEE
4I1	4	MEC
4W1	4	MEC
4R1	4	COBS
4G1	4	BT
4O1	4	ENC
4O2	4	ENC
4V1	4	EVD
4F1	4	ECE
4F2	4	ECE
4C1	4	COE
4C2	4	COE
4C3	4	COE
4C4	4	COE
4Q1	4	COPC
4Q2	4	COPC
3P1	3	COSE
3X1	3	AIML
MTEC	1	PG
1MEC	1	PG
1MCA	1	PG
MEST	1	PG
MSCI	1	PG
G1	1	PG
PGME	1	PG
MSCP	1	PG
MS1B	1	PG
PHD	1	PG
1STY	1	PG
METR	1	PG
2MCA	1	PG
MS2B	1	PG
2NDY	1	PG
MSCB	1	PG
1MEA	1	PG
\.


--
-- Data for Name: timetable; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.timetable (timetable_id, group_id, batch_id, classroom_id, course_id, session_type, faculty_code, day_of_week, slot_no, start_time, end_time, status) FROM stdin;
78	\N	1X2A	L010	UES103	P	ISS-RA	TUESDAY	1	08:00:00	09:40:00	\N
5	\N	1X1A	B105	UES013	P	JSK	FRIDAY	8	13:50:00	15:30:00	First Week
7	\N	1X1D	E311	UES013	T	AMK2	FRIDAY	8	13:50:00	14:40:00	\N
8	\N	1X1D	E311	UMA022	T	RA5	FRIDAY	9	14:40:00	15:30:00	\N
6	\N	1X1A	H221	UES013	P	YT	FRIDAY	8	13:50:00	15:30:00	Second Week
14	\N	1X1A	L007	UES103	P	CHP	MONDAY	5	11:20:00	13:00:00	\N
15	\N	1X1B	L008	UES103	P	\N	MONDAY	5	11:20:00	13:00:00	\N
16	\N	1X1C	L010	UES103	P	PCH	MONDAY	5	11:20:00	13:00:00	\N
39	\N	1X1D	G253A	UCB009	P	TA9	TUESDAY	5	11:20:00	13:00:00	\N
17	\N	1X1A	E311	UMA022	T	TA36	MONDAY	10	15:30:00	16:20:00	\N
23	\N	1X1A	E311	UES013	T	\N	MONDAY	11	16:20:00	17:10:00	\N
47	\N	1X1A	G253A	UCB009	P	TA3	WEDNESDAY	5	11:20:00	13:00:00	\N
48	\N	1X1C	G141	UCB009	P	TA31	WEDNESDAY	8	13:50:00	15:30:00	\N
49	\N	1X1D	L008	UES103	P	\N	WEDNESDAY	8	13:50:00	15:30:00	\N
18	\N	1X1B	G253A	UCB009	P	TA5	MONDAY	10	15:30:00	17:10:00	\N
22	\N	1X1D	H222	UES013	P	TA8	MONDAY	10	15:30:00	17:10:00	Second Week
31	\N	1X1B	E311	UES013	T	AAR	THURSDAY	10	15:30:00	16:20:00	\N
32	\N	1X1C	T302	UMA022	T	TA36	THURSDAY	10	15:30:00	16:20:00	\N
33	\N	1X1B	E311	UMA022	T	TA25	THURSDAY	11	16:20:00	17:10:00	\N
34	\N	1X1C	T302	UES013	T	\N	THURSDAY	11	16:20:00	17:10:00	\N
1	\N	1X1B	B105	UES013	P	JSK	FRIDAY	3	09:40:00	11:20:00	First Week
2	\N	1X1B	H221	UES013	P	ABP	FRIDAY	3	09:40:00	11:20:00	Second Week
19	\N	1X1C	B105	UES013	P	AJK	MONDAY	10	15:30:00	17:10:00	First Week
20	\N	1X1C	H221	UES013	P	TA7	MONDAY	10	15:30:00	17:10:00	Second Week
21	\N	1X1D	C201	UES013	P	AMK2	MONDAY	10	15:30:00	17:10:00	First Week
55	1X2	\N	T105	UES013	L	\N	FRIDAY	9	14:40:00	15:30:00	\N
62	\N	1X2C	E304	UES013	T	TA14	MONDAY	5	11:20:00	12:10:00	\N
63	\N	1X2C	E304	UMA022	T	TA36	MONDAY	6	12:10:00	13:00:00	\N
64	\N	1X2D	E305	UES013	T	TA13	MONDAY	6	12:10:00	13:00:00	\N
74	\N	1X2B	E304	UMA022	T	TA36	THURSDAY	8	13:50:00	14:40:00	\N
75	\N	1X2B	E305	UES013	T	\N	THURSDAY	9	14:40:00	15:30:00	\N
84	1X2	\N	T106	UES013	L	\N	TUESDAY	4	10:30:00	11:20:00	\N
12	1X1	\N	T105	UMA022	L	HG	MONDAY	3	09:40:00	10:30:00	\N
13	1X1	\N	T105	UES103	L	RAK	MONDAY	4	10:30:00	11:20:00	\N
24	1X1	\N	LT102	UCB009	L	DAV	MONDAY	12	17:10:00	18:00:00	\N
65	1X2	\N	LT102	UCB009	L	DAV	MONDAY	12	17:10:00	18:00:00	\N
25	1X1	\N	LT102	UMA022	L	MUK	MONDAY	13	18:00:00	18:50:00	\N
66	1X2	\N	LT102	UMA022	L	MUK	MONDAY	13	18:00:00	18:50:00	\N
37	1X1	\N	T105	UMA022	L	MG	TUESDAY	1	08:00:00	08:50:00	\N
83	1X2	\N	T106	UCB009	L	BM	TUESDAY	3	09:40:00	10:30:00	\N
85	1X2	\N	T106	UMA022	L	PKV	TUESDAY	5	11:20:00	12:10:00	\N
40	1X1	\N	T105	UES103	L	RAK	TUESDAY	9	14:40:00	15:30:00	\N
41	1X1	\N	T105	UCB009	L	PV	TUESDAY	10	15:30:00	16:20:00	\N
42	1X1	\N	T105	UAI101	L	RKR	TUESDAY	11	16:20:00	17:10:00	\N
43	1X1	\N	LT102	UES103	L	HSP	TUESDAY	12	17:10:00	18:00:00	\N
44	1X1	\N	LT102	UCB009	L	DAV	TUESDAY	13	18:00:00	18:50:00	\N
45	1X1	\N	T105	UES013	L	AMT	WEDNESDAY	1	08:00:00	08:50:00	\N
46	1X1	\N	T105	UMA022	L	HG	WEDNESDAY	2	08:50:00	09:40:00	\N
50	1X1	\N	T105	UCB009	L	PV	WEDNESDAY	10	15:30:00	16:20:00	\N
51	1X1	\N	LT102	UMA022	L	MUK	WEDNESDAY	12	17:10:00	18:00:00	\N
52	1X1	\N	LT102	UES103	L	HSP	WEDNESDAY	13	18:00:00	18:50:00	\N
69	1X2	\N	T105	UAI101	L	VJY	THURSDAY	1	08:00:00	08:50:00	\N
70	1X2	\N	T105	UCB009	L	BM	THURSDAY	2	08:50:00	09:40:00	\N
71	1X2	\N	T105	UES103	L	PCH	THURSDAY	3	09:40:00	10:30:00	\N
72	1X2	\N	T105	UEN008	L	DDK	THURSDAY	4	10:30:00	11:20:00	\N
28	1X1	\N	T105	UEN008	L	GAG	THURSDAY	7	13:00:00	13:50:00	\N
29	1X1	\N	T105	UAI101	L	RKR	THURSDAY	8	13:50:00	14:40:00	\N
35	1X1	\N	LT102	UCB009	L	DAV	THURSDAY	12	17:10:00	18:00:00	\N
76	1X2	\N	LT102	UCB009	L	DAV	THURSDAY	12	17:10:00	18:00:00	\N
36	1X1	\N	LT102	UMA022	L	MUK	THURSDAY	13	18:00:00	18:50:00	\N
77	1X2	\N	LT102	UMA022	L	MUK	THURSDAY	13	18:00:00	18:50:00	\N
3	1X1	\N	T105	UEN008	L	GAG	FRIDAY	5	11:20:00	12:10:00	\N
4	1X1	\N	T105	UCB009	L	PV	FRIDAY	6	12:10:00	13:00:00	\N
53	1X2	\N	T105	UES103	L	PCH	FRIDAY	7	13:00:00	13:50:00	\N
54	1X2	\N	T105	UMA022	L	PKV	FRIDAY	8	13:50:00	14:40:00	\N
9	1X1	\N	LT102	UES013	L	AKS	FRIDAY	12	17:10:00	18:00:00	\N
56	1X2	\N	LT103	UES013	L	SVG	FRIDAY	12	17:10:00	18:00:00	\N
10	1X1	\N	LT102	UES103	L	HSP	FRIDAY	13	18:00:00	18:50:00	\N
57	1X2	\N	LT102	UES103	L	HSP	FRIDAY	13	18:00:00	18:50:00	\N
26	1X1	\N	LT101	UES013	L	AKS	SATURDAY	4	10:30:00	11:20:00	\N
67	1X2	\N	LT102	UES013	L	SVG	SATURDAY	4	10:30:00	11:20:00	\N
27	1X1	\N	LT101	UES013	L	AKS	SATURDAY	5	11:20:00	12:10:00	\N
68	1X2	\N	LT102	UES013	L	SVG	SATURDAY	5	11:20:00	12:10:00	\N
158	\N	1G1C	G325	UPH013	P	\N	TUESDAY	1	08:00:00	09:40:00	\N
150	\N	1G1B	B109	UHU003	P	KBJ	THURSDAY	3	09:40:00	11:20:00	\N
151	\N	1G1C	G317	UHU003	P	\N	THURSDAY	3	09:40:00	11:20:00	\N
92	\N	1X2D	E304	UMA022	T	TA36	WEDNESDAY	2	08:50:00	09:40:00	\N
152	\N	1G1D	B223	UHU003	P	\N	THURSDAY	3	09:40:00	11:20:00	\N
132	\N	1G1A	B223	UHU003	P	EF	FRIDAY	5	11:20:00	13:00:00	\N
133	\N	1G1B	G325	UPH013	P	\N	FRIDAY	5	11:20:00	13:00:00	\N
135	\N	1G1D	D119	UES101	P	\N	FRIDAY	5	11:20:00	13:00:00	\N
97	1X2	\N	T105	UES013	L	\N	WEDNESDAY	9	14:40:00	15:30:00	\N
98	\N	1X2A	E304	UES013	T	\N	WEDNESDAY	10	15:30:00	16:20:00	\N
102	\N	1X2A	E304	UMA022	T	TA36	WEDNESDAY	11	16:20:00	17:10:00	\N
87	\N	1X2A	G114	UCB009	P	TA25	TUESDAY	8	13:50:00	15:30:00	\N
88	\N	1X2B	G141	UCB009	P	TA17	TUESDAY	8	13:50:00	15:30:00	\N
89	\N	1X2C	G253A	UCB009	P	TA29	TUESDAY	8	13:50:00	15:30:00	\N
99	\N	1X2B	L007	UES103	P	MNK-RA	WEDNESDAY	10	15:30:00	17:10:00	\N
100	\N	1X2C	L008	UES103	P	SUJ	WEDNESDAY	10	15:30:00	17:10:00	\N
101	\N	1X2D	L010	UES103	P	BDK-RA	WEDNESDAY	10	15:30:00	17:10:00	\N
109	\N	1J1A	E301	UMA015	T	\N	MONDAY	6	12:10:00	13:00:00	\N
110	1J1	\N	E301	UBMXXX	L	\N	MONDAY	9	14:40:00	15:30:00	\N
111	\N	1J1A	C309	UHU003	P	\N	MONDAY	10	15:30:00	17:10:00	\N
113	\N	1J1A	E301	UBM001	T	\N	THURSDAY	8	13:50:00	14:40:00	\N
141	\N	1G1A	G312	UPH013	P	PUL	MONDAY	10	15:30:00	17:10:00	\N
115	\N	1J1A	E301	UPH010	T	\N	THURSDAY	10	15:30:00	16:20:00	\N
116	1J1	\N	E301	UBMXXX	L	\N	THURSDAY	11	16:20:00	17:10:00	\N
117	1J1	\N	E301	UBMXXX	L	\N	TUESDAY	4	10:30:00	11:20:00	\N
120	1J1	\N	G325	UPH013	L	\N	TUESDAY	9	14:40:00	15:30:00	\N
142	\N	1G1B	CED CAD(CD119)	UES101	P	TRN	MONDAY	10	15:30:00	17:10:00	First Week
130	1G1	\N	T105	UMA005	L	\N	FRIDAY	3	09:40:00	10:30:00	\N
134	\N	1G1C	E306	UMA005	T	SPNP	FRIDAY	5	11:20:00	12:10:00	\N
136	\N	1G1C	T302	UPH013	T	SDV	FRIDAY	6	12:10:00	13:00:00	\N
137	1G1	\N	G325	UPH013	L	\N	FRIDAY	6	12:10:00	13:00:00	\N
139	1G1	\N	T105	UMA005	L	\N	MONDAY	8	13:50:00	14:40:00	\N
144	\N	1G1C	F313	UES101	T	\N	MONDAY	10	15:30:00	16:20:00	\N
145	\N	1G1D	T303	UPH013	T	\N	MONDAY	10	15:30:00	16:20:00	\N
146	1G1	\N	\N	LAB-1	L	PUL	MONDAY	11	16:20:00	17:10:00	\N
147	\N	1G1B	F312	UES101	T	\N	THURSDAY	1	08:00:00	08:50:00	\N
148	\N	1G1D	E306	UMA005	T	RA7	THURSDAY	1	08:00:00	08:50:00	\N
149	1G1	\N	\N	TRN/AP	L	\N	THURSDAY	2	08:50:00	09:40:00	\N
153	\N	1G1A	E306	UMA005	T	SPNP	THURSDAY	5	11:20:00	12:10:00	\N
154	\N	1G1D	F313	UES101	T	\N	THURSDAY	5	11:20:00	12:10:00	\N
155	\N	1G1A	T302	UPH013	T	\N	THURSDAY	6	12:10:00	13:00:00	\N
156	1G1	\N	\N	APC3	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
157	\N	1G1A	F312	UES101	T	\N	TUESDAY	1	08:00:00	08:50:00	\N
159	1G1	\N	\N	AMR	L	\N	TUESDAY	2	08:50:00	09:40:00	\N
162	1G1	\N	T105	UMA005	L	\N	TUESDAY	5	11:20:00	12:10:00	\N
163	\N	1G1A	T105	UMA022	T	\N	TUESDAY	6	12:10:00	13:00:00	\N
165	\N	1G1B	T303	UMA005	T	RA7	WEDNESDAY	1	08:00:00	08:50:00	\N
167	\N	1G1B	E306	UPH013	T	\N	WEDNESDAY	2	08:50:00	09:40:00	\N
168	1G1	\N	G325	UPH013	L	\N	WEDNESDAY	2	08:50:00	09:40:00	\N
90	1X2	\N	LT102	UES103	L	HSP	TUESDAY	12	17:10:00	18:00:00	\N
91	1X2	\N	LT102	UCB009	L	DAV	TUESDAY	13	18:00:00	18:50:00	\N
93	1X2	\N	T106	UCB009	L	BM	WEDNESDAY	3	09:40:00	10:30:00	\N
94	1X2	\N	T106	UAI101	L	VJY	WEDNESDAY	4	10:30:00	11:20:00	\N
95	1X2	\N	T105	UEN008	L	DDK	WEDNESDAY	7	13:00:00	13:50:00	\N
96	1X2	\N	T105	UMA022	L	PKV	WEDNESDAY	8	13:50:00	14:40:00	\N
103	1X2	\N	LT102	UMA022	L	MUK	WEDNESDAY	12	17:10:00	18:00:00	\N
104	1X2	\N	LT102	UES103	L	HSP	WEDNESDAY	13	18:00:00	18:50:00	\N
106	1J1	\N	E301	UPH010	L	SOM	MONDAY	3	09:40:00	10:30:00	\N
108	1J1	\N	E301	UMA015	L	DG	MONDAY	5	11:20:00	12:10:00	\N
138	1G1	\N	T105	UES101	L	TRN	MONDAY	7	13:00:00	13:50:00	\N
140	1G1	\N	T105	UBT008	L	JM	MONDAY	9	14:40:00	15:30:00	\N
160	1G1	\N	T105	UBT008	L	JM	TUESDAY	3	09:40:00	10:30:00	\N
161	1G1	\N	T105	UPH013	L	PPS	TUESDAY	4	10:30:00	11:20:00	\N
118	1J1	\N	E301	UMA015	L	DG	TUESDAY	5	11:20:00	12:10:00	\N
121	1J1	\N	E301	UPH010	L	SOM	TUESDAY	10	15:30:00	16:20:00	\N
122	1J1	\N	E301	UPH010	L	SOM	WEDNESDAY	2	08:50:00	09:40:00	\N
169	1G1	\N	T105	UHU003	L	EF	WEDNESDAY	3	09:40:00	10:30:00	\N
123	1J1	\N	E301	UHU003	L	KBJ	WEDNESDAY	3	09:40:00	10:30:00	\N
170	1G1	\N	T105	UPH013	L	PPS	WEDNESDAY	4	10:30:00	11:20:00	\N
171	1G1	\N	T105	UES101	L	TRN	WEDNESDAY	5	11:20:00	12:10:00	\N
124	1J1	\N	E301	UMA015	L	DG	WEDNESDAY	6	12:10:00	13:00:00	\N
127	1J1	\N	E301	UBM001	L	DBD	WEDNESDAY	10	15:30:00	16:20:00	\N
112	1J1	\N	E301	UMA015	L	DG	THURSDAY	5	11:20:00	12:10:00	\N
114	1J1	\N	E301	UHU003	L	KBJ	THURSDAY	9	14:40:00	15:30:00	\N
128	1G1	\N	T105	UBT008	L	JM	FRIDAY	1	08:00:00	08:50:00	\N
129	1G1	\N	T105	UHU003	L	EF	FRIDAY	2	08:50:00	09:40:00	\N
131	1G1	\N	T105	UPH013	L	PPS	FRIDAY	4	10:30:00	11:20:00	\N
105	1J1	\N	E301	UBM001	L	DBD	FRIDAY	4	10:30:00	11:20:00	\N
173	\N	1R1C	E301	UPH014	T	\N	FRIDAY	2	08:50:00	09:40:00	\N
175	\N	1R1A	E306	UCT101	T	SMA	FRIDAY	4	10:30:00	11:20:00	\N
179	\N	1R1A	G325	UPH014	P	\N	MONDAY	1	08:00:00	09:40:00	\N
180	1R1	\N	G325	UPH013	L	\N	MONDAY	2	08:50:00	09:40:00	\N
174	\N	1R1C	H222	UEE002	P	SUM	FRIDAY	3	09:40:00	11:20:00	\N
213	\N	1C1E	B105	UES013	P	JSK	FRIDAY	3	09:40:00	11:20:00	Second Week
214	\N	1C1C	H221	UES013	P	SVG	FRIDAY	5	11:20:00	13:00:00	First Week
184	\N	1R1B	E106	UCT101	T	SMA	MONDAY	7	13:00:00	13:50:00	\N
244	\N	1C1E	L003	UES103	P	CHP	TUESDAY	3	09:40:00	11:20:00	\N
191	\N	1R1C	G325	UPH014	P	\N	THURSDAY	5	11:20:00	13:00:00	\N
206	\N	1R1B	G325	UPH014	P	RKU	WEDNESDAY	5	11:20:00	13:00:00	\N
207	\N	1R1C	L010	UCT104	P	RKU	WEDNESDAY	5	11:20:00	13:00:00	\N
192	1R1	\N	G325	UPH013	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
193	\N	1R1B	E306	UPH014	T	RKU	THURSDAY	9	14:40:00	15:30:00	\N
194	\N	1R1C	E106	UCT101	T	SMA	THURSDAY	9	14:40:00	15:30:00	\N
216	\N	1C1D	H222	UES013	P	TA6	FRIDAY	5	11:20:00	13:00:00	First Week
215	\N	1C1C	H221	UES013	P	\N	FRIDAY	5	11:20:00	13:00:00	Second Week
217	\N	1C1D	H222	UES013	P	\N	FRIDAY	5	11:20:00	13:00:00	Second Week
223	\N	1C1A	L011	UES103	P	RAK	MONDAY	5	11:20:00	13:00:00	\N
178	\N	1R1B	H221	UEE002	P	SUM	FRIDAY	8	13:50:00	15:30:00	\N
200	\N	1R1A	C309	UHU011	P	PA	TUESDAY	8	13:50:00	15:30:00	\N
208	\N	1R1A	E306	UPH014	T	\N	WEDNESDAY	6	12:10:00	13:00:00	\N
209	1R1	\N	\N	LAB-3	L	RKU	WEDNESDAY	6	12:10:00	13:00:00	\N
210	\N	1C1E	E304	UMA022	T	RA1	FRIDAY	1	08:00:00	08:50:00	\N
211	\N	1C1E	E304	UES013	T	TA12	FRIDAY	2	08:50:00	09:40:00	\N
225	\N	1C1C	L010	UES103	P	ISS-RA	MONDAY	8	13:50:00	15:30:00	\N
234	\N	1C1B	L010	UES103	P	MNK-RA	THURSDAY	8	13:50:00	15:30:00	\N
235	\N	1C1D	L003	UES103	P	ISS-RA	THURSDAY	8	13:50:00	15:30:00	\N
187	\N	1R1A	L401	UCT104	P	RKU	MONDAY	10	15:30:00	17:10:00	\N
222	\N	1C1B	E304	UES013	T	TA13	MONDAY	4	10:30:00	11:20:00	\N
224	\N	1C1B	E305	UMA022	T	ANU	MONDAY	5	11:20:00	12:10:00	\N
195	\N	1R1C	B109	UHU011	P	PA	THURSDAY	10	15:30:00	17:10:00	\N
201	\N	1R1A	H221	UEE002	P	SUM	TUESDAY	10	15:30:00	17:10:00	\N
202	\N	1R1B	L312	UCT104	P	RKU	TUESDAY	10	15:30:00	17:10:00	\N
212	\N	1C1E	H221	UES013	P	ABP	FRIDAY	3	09:40:00	11:20:00	First Week
230	\N	1C1D	E301	UMA022	T	ANU	THURSDAY	3	09:40:00	10:30:00	\N
231	\N	1C1D	E301	UES013	T	TA14	THURSDAY	4	10:30:00	11:20:00	\N
243	\N	1C1A	E304	UES013	T	TA12	TUESDAY	3	09:40:00	10:30:00	\N
245	\N	1C1A	E304	UMA022	T	ANU	TUESDAY	4	10:30:00	11:20:00	\N
256	\N	1C1C	E304	UMA022	T	TA5	WEDNESDAY	3	09:40:00	10:30:00	\N
257	\N	1C1C	E304	UES013	T	\N	WEDNESDAY	4	10:30:00	11:20:00	\N
221	1C1	\N	LP103	UCB009	L	BG	MONDAY	3	09:40:00	10:30:00	\N
226	1C1	\N	LT102	UCB009	L	DAV	MONDAY	12	17:10:00	18:00:00	\N
227	1C1	\N	LT102	UMA022	L	MUK	MONDAY	13	18:00:00	18:50:00	\N
246	1C1	\N	LP103	UES013	L	SVG	TUESDAY	8	13:50:00	14:40:00	\N
247	1C1	\N	LP103	UEN008	L	GAG	TUESDAY	9	14:40:00	15:30:00	\N
249	1C1	\N	LP103	UMA022	L	MG	TUESDAY	11	16:20:00	17:10:00	\N
250	1C1	\N	LT102	UES103	L	HSP	TUESDAY	12	17:10:00	18:00:00	\N
251	1C1	\N	LT102	UCB009	L	DAV	TUESDAY	13	18:00:00	18:50:00	\N
258	1C1	\N	LP103	UES013	L	SVG	WEDNESDAY	5	11:20:00	12:10:00	\N
232	1C1	\N	LP103	UES103	L	VAA	THURSDAY	5	11:20:00	12:10:00	\N
233	1C1	\N	LP103	UCB009	L	BG	THURSDAY	6	12:10:00	13:00:00	\N
236	1C1	\N	LP103	UES013	L	SVG	THURSDAY	10	15:30:00	16:20:00	\N
237	1C1	\N	LP103	UMA022	L	MG	THURSDAY	11	16:20:00	17:10:00	\N
238	1C1	\N	LT102	UCB009	L	DAV	THURSDAY	12	17:10:00	18:00:00	\N
239	1C1	\N	LT102	UMA022	L	MUK	THURSDAY	13	18:00:00	18:50:00	\N
218	1C1	\N	LT103	UES013	L	SVG	FRIDAY	12	17:10:00	18:00:00	\N
219	1C1	\N	LT102	UES103	L	HSP	FRIDAY	13	18:00:00	18:50:00	\N
228	1C1	\N	LT102	UES013	L	SVG	SATURDAY	4	10:30:00	11:20:00	\N
229	1C1	\N	LT102	UES013	L	SVG	SATURDAY	5	11:20:00	12:10:00	\N
181	1R1	\N	E108	UCT101	L	SMA	MONDAY	3	09:40:00	10:30:00	\N
182	1R1	\N	E108	UCT104	L	RKU	MONDAY	4	10:30:00	11:20:00	\N
183	1R1	\N	E108	UPH014	L	RKU	MONDAY	5	11:20:00	12:10:00	\N
185	1R1	\N	E108	UHU011	L	PA	MONDAY	8	13:50:00	14:40:00	\N
186	1R1	\N	E108	UEE002	L	SUM	MONDAY	9	14:40:00	15:30:00	\N
196	1R1	\N	E108	UPH014	L	RKU	TUESDAY	2	08:50:00	09:40:00	\N
198	1R1	\N	E108	UCT104	L	RKU	TUESDAY	4	10:30:00	11:20:00	\N
199	1R1	\N	E108	UCT102	L	RJK	TUESDAY	5	11:20:00	12:10:00	\N
203	1R1	\N	E108	UPH014	L	RKU	WEDNESDAY	2	08:50:00	09:40:00	\N
204	1R1	\N	E108	UEE002	L	SUM	WEDNESDAY	3	09:40:00	10:30:00	\N
205	1R1	\N	E108	UCT104	L	RKU	WEDNESDAY	4	10:30:00	11:20:00	\N
189	1R1	\N	E108	UEE002	L	SUM	THURSDAY	3	09:40:00	10:30:00	\N
190	1R1	\N	E108	UCT102	L	RJK	THURSDAY	4	10:30:00	11:20:00	\N
176	1R1	\N	E108	UCT102	L	RJK	FRIDAY	5	11:20:00	12:10:00	\N
177	1R1	\N	E108	UCT101	L	SMA	FRIDAY	6	12:10:00	13:00:00	\N
266	\N	1D1C	D119	UES101	P	\N	FRIDAY	1	08:00:00	09:40:00	\N
278	\N	1D1B	G310	UPH013	P	\N	MONDAY	5	11:20:00	13:00:00	\N
280	\N	1D1E	G317	UHU003	P	\N	MONDAY	5	11:20:00	13:00:00	\N
307	\N	1D1D	B109	UHU003	P	PA	TUESDAY	5	11:20:00	13:00:00	\N
297	\N	1D1A	SHOP	UES102	P	DG	THURSDAY	5	11:20:00	13:00:00	Second Week
283	\N	1D1B	D119	UES101	P	\N	MONDAY	8	13:50:00	15:30:00	Second Week
273	1D1	\N	\N	`	L	\N	MONDAY	1	08:00:00	08:50:00	\N
274	\N	1D1C	F312	UES101	T	\N	MONDAY	3	09:40:00	10:30:00	\N
275	\N	1D1E	T303	UMA023	T	TA33	MONDAY	4	10:30:00	11:20:00	\N
284	\N	1D1C	LAB	UPH013	P	\N	MONDAY	8	13:50:00	15:30:00	\N
277	\N	1D1A	F310	UES101	T	\N	MONDAY	5	11:20:00	12:10:00	\N
279	\N	1D1C	E306	UPH013	T	\N	MONDAY	5	11:20:00	12:10:00	\N
281	1D1	\N	\N	MNK/AP	L	\N	MONDAY	6	12:10:00	13:00:00	\N
286	\N	1D1A	T303	UMA023	T	SNA	MONDAY	9	14:40:00	15:30:00	\N
285	\N	1D1D	G310	UPH013	P	\N	MONDAY	8	13:50:00	15:30:00	\N
310	\N	1D1A	G317	UHU003	P	\N	TUESDAY	8	13:50:00	15:30:00	\N
311	\N	1D1B	B223	UHU003	P	\N	TUESDAY	8	13:50:00	15:30:00	\N
323	\N	1D1C	C309	UHU003	P	\N	WEDNESDAY	8	13:50:00	15:30:00	\N
326	\N	1D1D	D119	UES101	P	\N	WEDNESDAY	10	15:30:00	17:10:00	\N
294	1D1	\N	APC8	LAB-3	L	\N	THURSDAY	2	08:50:00	09:40:00	\N
260	\N	1C1D	G253A	UCB009	P	TA38	WEDNESDAY	8	13:50:00	15:30:00	Second Week
261	\N	1C1E	G114	UCB009	P	TA20	WEDNESDAY	8	13:50:00	15:30:00	Second Week
282	\N	1D1B	CED CAD(CD119)	UES101	P	MNK	MONDAY	8	13:50:00	15:30:00	First Week
301	\N	1D1D	F313	UES101	T	\N	TUESDAY	1	08:00:00	08:50:00	\N
302	\N	1D1A	E301	UPH013	T	\N	TUESDAY	2	08:50:00	09:40:00	\N
303	\N	1D1B	E306	UPH013	T	\N	TUESDAY	2	08:50:00	09:40:00	\N
304	1D1	\N	\N	RF2	L	\N	TUESDAY	2	08:50:00	09:40:00	\N
306	\N	1D1C	E312	UMA023	T	TA32	TUESDAY	5	11:20:00	12:10:00	\N
308	\N	1D1E	F310	UES101	T	\N	TUESDAY	5	11:20:00	12:10:00	\N
319	\N	1D1B	E312	UMA023	T	TA32	WEDNESDAY	5	11:20:00	12:10:00	\N
320	\N	1D1D	E306	UPH013	T	\N	WEDNESDAY	5	11:20:00	12:10:00	\N
321	\N	1D1E	E301	UPH013	T	\N	WEDNESDAY	5	11:20:00	12:10:00	\N
322	\N	1D1B	E312	UPH013	T	\N	WEDNESDAY	6	12:10:00	13:00:00	\N
324	\N	1D1D	E312	UMA023	T	TA32	WEDNESDAY	9	14:40:00	15:30:00	\N
325	\N	1D1B	F306	UES101	T	\N	WEDNESDAY	10	15:30:00	16:20:00	\N
327	1D1	\N	\N	MNK/AP	L	\N	WEDNESDAY	11	16:20:00	17:10:00	\N
330	\N	1A1H	E304	UES013	T	TA3	FRIDAY	3	09:40:00	10:30:00	\N
331	\N	1A1H	E304	UMA022	T	MG	FRIDAY	4	10:30:00	11:20:00	\N
346	\N	1A1A	E305	UES013	T	MBD	MONDAY	9	14:40:00	15:30:00	\N
337	1A1	\N	LP101	UES013	L	MBD	MONDAY	4	10:30:00	11:20:00	\N
259	1C1	\N	LP103	UMA022	L	MG	WEDNESDAY	6	12:10:00	13:00:00	\N
262	1C1	\N	LP103	UEN008	L	GAG	WEDNESDAY	10	15:30:00	16:20:00	\N
263	1C1	\N	LP103	UES103	L	VAA	WEDNESDAY	11	16:20:00	17:10:00	\N
264	1C1	\N	LT102	UMA022	L	MUK	WEDNESDAY	12	17:10:00	18:00:00	\N
265	1C1	\N	LT102	UES103	L	HSP	WEDNESDAY	13	18:00:00	18:50:00	\N
332	1A1	\N	LP101	UES103	L	CHP	FRIDAY	5	11:20:00	12:10:00	\N
333	1A1	\N	LT103	UES013	L	SVG	FRIDAY	12	17:10:00	18:00:00	\N
334	1A1	\N	LT102	UES103	L	HSP	FRIDAY	13	18:00:00	18:50:00	\N
276	1D1	\N	\N	APC2	L	TA33	MONDAY	4	10:30:00	11:20:00	\N
287	1D1	\N	G325	UPH013	L	SNA	MONDAY	9	14:40:00	15:30:00	\N
288	1D1	\N	LP101	UPH013	L	SAK	MONDAY	10	15:30:00	16:20:00	\N
289	1D1	\N	LT102	UMA023	L	SYV	MONDAY	11	16:20:00	17:10:00	\N
291	1D1	\N	LT101	UES101	L	SBH	MONDAY	13	18:00:00	18:50:00	\N
305	1D1	\N	LP104	UES101	L	MNK	TUESDAY	3	09:40:00	10:30:00	\N
309	1D1	\N	\N	APC8	L	PA	TUESDAY	6	12:10:00	13:00:00	\N
312	1D1	\N	LT101	UMA023	L	SYV	TUESDAY	10	15:30:00	16:20:00	\N
313	1D1	\N	LT101	UMA023	L	SSB	TUESDAY	12	17:10:00	18:00:00	\N
314	1D1	\N	LT101	UES101	L	SBH	TUESDAY	13	18:00:00	18:50:00	\N
315	1D1	\N	LP105	UES102	L	DG	WEDNESDAY	3	09:40:00	10:30:00	\N
316	1D1	\N	LP105	UHU003	L	GK	WEDNESDAY	4	10:30:00	11:20:00	\N
328	1D1	\N	LT101	UMA023	L	SSB	WEDNESDAY	12	17:10:00	18:00:00	\N
329	1D1	\N	LT101	UES102	L	SAT	WEDNESDAY	13	18:00:00	18:50:00	\N
295	1D1	\N	LT101	UMA023	L	SYV	THURSDAY	3	09:40:00	10:30:00	\N
296	1D1	\N	LP105	UES102	L	DG	THURSDAY	4	10:30:00	11:20:00	\N
298	1D1	\N	LP105	UPH013	L	SAK	THURSDAY	7	13:00:00	13:50:00	\N
299	1D1	\N	LT101	UPH013	L	LKB	THURSDAY	12	17:10:00	18:00:00	\N
300	1D1	\N	LT101	UMA023	L	SSB	THURSDAY	13	18:00:00	18:50:00	\N
267	1D1	\N	LP105	UES101	L	MNK	FRIDAY	3	09:40:00	10:30:00	\N
268	1D1	\N	LP105	UHU003	L	GK	FRIDAY	4	10:30:00	11:20:00	\N
269	1D1	\N	LP105	UPH013	L	SAK	FRIDAY	6	12:10:00	13:00:00	\N
271	1D1	\N	LT101	UPH013	L	LKB	FRIDAY	13	18:00:00	18:50:00	\N
347	\N	1A1A	E304	UMA022	T	VKS	MONDAY	10	15:30:00	16:20:00	\N
348	\N	1A1B	E305	UES013	T	MBD	MONDAY	10	15:30:00	16:20:00	\N
354	\N	1A1B	E304	UMA022	T	VKS	MONDAY	11	16:20:00	17:10:00	\N
422	\N	1A2A	L007	UES103	P	SND	MONDAY	3	09:40:00	11:20:00	\N
423	\N	1A2B	L008	UES103	P	JAS	MONDAY	3	09:40:00	11:20:00	\N
363	\N	1A1F	E305	UES013	T	TA3	THURSDAY	1	08:00:00	08:50:00	\N
364	\N	1A1G	E304	UMA022	T	SS	THURSDAY	1	08:00:00	08:50:00	\N
365	\N	1A1F	E304	UMA022	T	SS	THURSDAY	2	08:50:00	09:40:00	\N
366	\N	1A1G	E305	UES013	T	TA3	THURSDAY	2	08:50:00	09:40:00	\N
424	\N	1A2C	L010	UES103	P	ISH-RA	MONDAY	3	09:40:00	11:20:00	\N
425	\N	1A2D	G114	UCB009	P	BM	MONDAY	3	09:40:00	11:20:00	\N
426	\N	1A2E	G141	UCB009	P	MNC	MONDAY	3	09:40:00	11:20:00	\N
370	\N	1A1E	E305	UES013	T	TA2	THURSDAY	10	15:30:00	16:20:00	\N
371	\N	1A1E	E305	UMA022	T	SS	THURSDAY	11	16:20:00	17:10:00	\N
427	\N	1A2F	G253A	UCB009	P	TA24	MONDAY	3	09:40:00	11:20:00	\N
430	\N	1A2H	H222	UES013	P	NIN	MONDAY	3	09:40:00	11:20:00	First Week
379	\N	1A1E	H222	UES013	P	MBD	TUESDAY	8	13:50:00	15:30:00	First Week
378	\N	1A1D	E305	UES013	T	TA2	TUESDAY	8	13:50:00	14:40:00	\N
383	\N	1A1D	E305	UMA022	T	SS	TUESDAY	9	14:40:00	15:30:00	\N
380	\N	1A1E	B105	UES013	P	HDJ	TUESDAY	8	13:50:00	15:30:00	Second Week
395	\N	1A1H	H222	UES013	P	TA12	WEDNESDAY	5	11:20:00	13:00:00	First Week
398	\N	1A1A	H221	UES013	P	PAW	WEDNESDAY	10	15:30:00	17:10:00	First Week
400	\N	1A1B	H222	UES013	P	SJ	WEDNESDAY	10	15:30:00	17:10:00	First Week
396	\N	1A1H	H222	UES013	P	\N	WEDNESDAY	5	11:20:00	13:00:00	Second Week
375	\N	1A1A	L007	UES103	P	VAA	TUESDAY	8	13:50:00	15:30:00	\N
376	\N	1A1B	L008	UES103	P	ISS-RA	TUESDAY	8	13:50:00	15:30:00	\N
377	\N	1A1C	L010	UES103	P	MNK-RA	TUESDAY	8	13:50:00	15:30:00	\N
392	\N	1A1C	E305	UES013	T	TA2	WEDNESDAY	5	11:20:00	12:10:00	\N
397	\N	1A1C	E305	UMA022	T	MUK	WEDNESDAY	6	12:10:00	13:00:00	\N
381	\N	1A1F	H223	UES013	P	TA14	TUESDAY	8	13:50:00	15:30:00	First Week
393	\N	1A1G	H221	UES013	P	MBD	WEDNESDAY	5	11:20:00	13:00:00	First Week
394	\N	1A1G	B105	UES013	P	AAR	WEDNESDAY	5	11:20:00	13:00:00	Second Week
382	\N	1A1F	H223	UES013	P	\N	TUESDAY	8	13:50:00	15:30:00	Second Week
349	\N	1A1D	L010	UES103	P	HRS	MONDAY	10	15:30:00	17:10:00	\N
350	\N	1A1E	L007	UES103	P	CHP	MONDAY	10	15:30:00	17:10:00	\N
408	\N	1A2F	E305	UES013	T	SS	FRIDAY	5	11:20:00	12:10:00	\N
409	\N	1A2F	E305	UMA022	T	TA11	FRIDAY	6	12:10:00	13:00:00	\N
351	\N	1A1F	L008	UES103	P	SND	MONDAY	10	15:30:00	17:10:00	\N
352	\N	1A1G	G114	UCB009	P	SNS	MONDAY	10	15:30:00	17:10:00	\N
418	\N	1A2G	E304	UES013	T	TA8	MONDAY	1	08:00:00	08:50:00	\N
419	\N	1A2H	E305	UMA022	T	ANK	MONDAY	1	08:00:00	08:50:00	\N
420	\N	1A2G	E304	UMA022	T	ANK	MONDAY	2	08:50:00	09:40:00	\N
421	\N	1A2H	E305	UES013	T	TA7	MONDAY	2	08:50:00	09:40:00	\N
356	1A1	\N	LT102	UMA022	L	MUK	MONDAY	13	18:00:00	18:50:00	\N
374	1A1	\N	LP101	UMA022	L	VKS	TUESDAY	7	13:00:00	13:50:00	\N
384	1A1	\N	LP101	UES103	L	CHP	TUESDAY	10	15:30:00	16:20:00	\N
385	1A1	\N	LP101	UES013	L	MBD	TUESDAY	11	16:20:00	17:10:00	\N
386	1A1	\N	LT102	UES103	L	HSP	TUESDAY	12	17:10:00	18:00:00	\N
387	1A1	\N	LT102	UCB009	L	DAV	TUESDAY	13	18:00:00	18:50:00	\N
389	1A1	\N	LP101	UES013	L	MBD	WEDNESDAY	2	08:50:00	09:40:00	\N
390	1A1	\N	LP101	UCB009	L	SBA	WEDNESDAY	3	09:40:00	10:30:00	\N
391	1A1	\N	LP101	UMA022	L	VKS	WEDNESDAY	4	10:30:00	11:20:00	\N
402	1A1	\N	LT102	UMA022	L	MUK	WEDNESDAY	12	17:10:00	18:00:00	\N
403	1A1	\N	LT102	UES103	L	HSP	WEDNESDAY	13	18:00:00	18:50:00	\N
367	1A1	\N	LP101	UEN008	L	SV	THURSDAY	7	13:00:00	13:50:00	\N
368	1A1	\N	LP101	UMA022	L	VKS	THURSDAY	8	13:50:00	14:40:00	\N
369	1A1	\N	LP101	UCB009	L	SBA	THURSDAY	9	14:40:00	15:30:00	\N
372	1A1	\N	LT102	UCB009	L	DAV	THURSDAY	12	17:10:00	18:00:00	\N
373	1A1	\N	LT102	UMA022	L	MUK	THURSDAY	13	18:00:00	18:50:00	\N
404	1A2	\N	LP101	UES103	L	SND	FRIDAY	1	08:00:00	08:50:00	\N
405	1A2	\N	LP101	UES013	L	SS	FRIDAY	2	08:50:00	09:40:00	\N
407	1A2	\N	LP101	UCB009	L	MRP	FRIDAY	4	10:30:00	11:20:00	\N
410	1A2	\N	LT103	UES013	L	SVG	FRIDAY	12	17:10:00	18:00:00	\N
411	1A2	\N	LT102	UES103	L	HSP	FRIDAY	13	18:00:00	18:50:00	\N
357	1A1	\N	LT102	UES013	L	SVG	SATURDAY	4	10:30:00	11:20:00	\N
358	1A1	\N	LT102	UES013	L	SVG	SATURDAY	5	11:20:00	12:10:00	\N
353	\N	1A1H	G141	UCB009	P	RKD	MONDAY	10	15:30:00	17:10:00	\N
359	\N	1A1C	H221	UES013	P	TA12	THURSDAY	1	08:00:00	09:40:00	First Week
399	\N	1A1A	H221	UES013	P	\N	WEDNESDAY	10	15:30:00	17:10:00	Second Week
401	\N	1A1B	H222	UES013	P	\N	WEDNESDAY	10	15:30:00	17:10:00	Second Week
428	\N	1A2G	H221	UES013	P	SS	MONDAY	3	09:40:00	11:20:00	First Week
429	\N	1A2G	B105	UES013	P	AAR	MONDAY	3	09:40:00	11:20:00	Second Week
452	\N	1A2G	L007	UES103	P	SND	TUESDAY	1	08:00:00	09:40:00	\N
431	\N	1A2H	H222	UES013	P	\N	MONDAY	3	09:40:00	11:20:00	Second Week
504	\N	1A3G	G114	UCB009	P	SBA	THURSDAY	5	11:20:00	13:00:00	\N
505	\N	1A3H	G141	UCB009	P	SNS	THURSDAY	5	11:20:00	13:00:00	\N
446	\N	1A2B	H222	UES013	P	NIN	THURSDAY	10	15:30:00	17:10:00	First Week
447	\N	1A2B	C201	UES013	P	JSK	THURSDAY	10	15:30:00	17:10:00	Second Week
438	\N	1A2D	E304	UES013	T	TA7	THURSDAY	3	09:40:00	10:30:00	\N
439	\N	1A2E	E305	UMA022	T	TA11	THURSDAY	3	09:40:00	10:30:00	\N
440	\N	1A2D	E304	UMA022	T	SS	THURSDAY	4	10:30:00	11:20:00	\N
441	\N	1A2E	E305	UES013	T	TA7	THURSDAY	4	10:30:00	11:20:00	\N
507	\N	1A3G	H221	UES013	P	SS	THURSDAY	10	15:30:00	17:10:00	Second Week
508	\N	1A3H	C201	UES013	P	JSK	THURSDAY	10	15:30:00	17:10:00	First Week
509	\N	1A3H	H222	UES013	P	NIN	THURSDAY	10	15:30:00	17:10:00	Second Week
445	\N	1A2A	H221	UES013	P	\N	THURSDAY	10	15:30:00	17:10:00	Second Week
450	\N	1A2A	E304	UMA022	T	TA14	TUESDAY	1	08:00:00	08:50:00	\N
451	\N	1A2B	E305	UES013	T	TA7	TUESDAY	1	08:00:00	08:50:00	\N
454	\N	1A2A	E304	UES013	T	TA8	TUESDAY	2	08:50:00	09:40:00	\N
455	\N	1A2B	E305	UMA022	T	SMC	TUESDAY	2	08:50:00	09:40:00	\N
506	\N	1A3G	B105	UES013	P	\N	THURSDAY	10	15:30:00	17:10:00	First Week
462	\N	1A2C	E305	UES013	T	SS	WEDNESDAY	3	09:40:00	10:30:00	\N
469	\N	1A2C	E305	UMA022	T	TA17	WEDNESDAY	4	10:30:00	11:20:00	\N
470	\N	1A2C	H221	UES013	P	PBK	WEDNESDAY	8	13:50:00	15:30:00	First Week
471	\N	1A2C	B105	UES013	P	JSK	WEDNESDAY	8	13:50:00	15:30:00	Second Week
472	\N	1A2D	H222	UES013	P	TA4	WEDNESDAY	8	13:50:00	15:30:00	First Week
473	\N	1A2D	C201	UES013	P	AAR	WEDNESDAY	8	13:50:00	15:30:00	Second Week
478	\N	1A3G	E311	UES013	T	HDJ	FRIDAY	4	10:30:00	11:20:00	\N
479	\N	1A3H	T302	UMA022	T	TA16	FRIDAY	4	10:30:00	11:20:00	\N
480	\N	1A3G	E311	UMA022	T	TA15	FRIDAY	5	11:20:00	12:10:00	\N
481	\N	1A3H	T302	UES013	T	AMK2	FRIDAY	5	11:20:00	12:10:00	\N
444	\N	1A2A	H221	UES013	P	SS	THURSDAY	10	15:30:00	17:10:00	First Week
490	\N	1A3C	E311	UES013	T	UKS	MONDAY	3	09:40:00	10:30:00	\N
491	\N	1A3D	T302	UMA022	T	TA40	MONDAY	3	09:40:00	10:30:00	\N
492	\N	1A3C	E311	UMA022	T	ANK	MONDAY	4	10:30:00	11:20:00	\N
493	\N	1A3D	T302	UES013	T	\N	MONDAY	4	10:30:00	11:20:00	\N
432	1A2	\N	LP101	UMA022	L	MUK	MONDAY	8	13:50:00	14:40:00	\N
433	1A2	\N	LP101	UES013	L	SS	MONDAY	9	14:40:00	15:30:00	\N
434	1A2	\N	LT102	UCB009	L	DAV	MONDAY	12	17:10:00	18:00:00	\N
496	1A3	\N	LT102	UCB009	L	DAV	MONDAY	12	17:10:00	18:00:00	\N
435	1A2	\N	LT102	UMA022	L	MUK	MONDAY	13	18:00:00	18:50:00	\N
497	1A3	\N	LT102	UMA022	L	MUK	MONDAY	13	18:00:00	18:50:00	\N
512	1A3	\N	LP101	UES103	L	VAA	TUESDAY	1	08:00:00	08:50:00	\N
513	1A3	\N	LP101	UCB009	L	MNC	TUESDAY	2	08:50:00	09:40:00	\N
456	1A2	\N	LP101	UEN008	L	NTP	TUESDAY	3	09:40:00	10:30:00	\N
457	1A2	\N	LP101	UES103	L	SND	TUESDAY	4	10:30:00	11:20:00	\N
458	1A2	\N	LP101	UMA022	L	MUK	TUESDAY	5	11:20:00	12:10:00	\N
459	1A2	\N	LP101	UES013	L	SS	TUESDAY	6	12:10:00	13:00:00	\N
460	1A2	\N	LT102	UES103	L	HSP	TUESDAY	12	17:10:00	18:00:00	\N
461	1A2	\N	LT102	UCB009	L	DAV	TUESDAY	13	18:00:00	18:50:00	\N
474	1A2	\N	LP101	UCB009	L	MRP	WEDNESDAY	10	15:30:00	16:20:00	\N
475	1A2	\N	LP101	UES103	L	SND	WEDNESDAY	11	16:20:00	17:10:00	\N
477	1A2	\N	LT102	UES103	L	HSP	WEDNESDAY	13	18:00:00	18:50:00	\N
500	1A3	\N	LP101	UCB009	L	MNC	THURSDAY	1	08:00:00	08:50:00	\N
501	1A3	\N	LP101	UES103	L	VAA	THURSDAY	2	08:50:00	09:40:00	\N
502	1A3	\N	LP101	UES013	L	AAR	THURSDAY	3	09:40:00	10:30:00	\N
503	1A3	\N	LP101	UMA022	L	MG	THURSDAY	4	10:30:00	11:20:00	\N
442	1A2	\N	LP101	UCB009	L	MRP	THURSDAY	5	11:20:00	12:10:00	\N
443	1A2	\N	LP101	UEN008	L	NTP	THURSDAY	6	12:10:00	13:00:00	\N
448	1A2	\N	LT102	UCB009	L	DAV	THURSDAY	12	17:10:00	18:00:00	\N
510	1A3	\N	LT102	UCB009	L	DAV	THURSDAY	12	17:10:00	18:00:00	\N
449	1A2	\N	LT102	UMA022	L	MUK	THURSDAY	13	18:00:00	18:50:00	\N
511	1A3	\N	LT102	UMA022	L	MUK	THURSDAY	13	18:00:00	18:50:00	\N
482	1A3	\N	LP101	UMA022	L	MG	FRIDAY	8	13:50:00	14:40:00	\N
483	1A3	\N	LP101	UCB009	L	MNC	FRIDAY	9	14:40:00	15:30:00	\N
484	1A3	\N	LT102	UES013	L	AKS	FRIDAY	12	17:10:00	18:00:00	\N
485	1A3	\N	LT102	UES103	L	HSP	FRIDAY	13	18:00:00	18:50:00	\N
436	1A2	\N	LT102	UES013	L	SVG	SATURDAY	4	10:30:00	11:20:00	\N
498	1A3	\N	LT101	UES013	L	AKS	SATURDAY	4	10:30:00	11:20:00	\N
437	1A2	\N	LT102	UES013	L	SVG	SATURDAY	5	11:20:00	12:10:00	\N
499	1A3	\N	LT101	UES013	L	AKS	SATURDAY	5	11:20:00	12:10:00	\N
79	\N	1X2C	H221	UES013	P	\N	TUESDAY	1	08:00:00	09:40:00	First Week
515	\N	1A3B	G141	UCB009	P	TA22	TUESDAY	3	09:40:00	11:20:00	\N
516	\N	1A3C	G253A	UCB009	P	TA24	TUESDAY	3	09:40:00	11:20:00	\N
517	\N	1A3D	L007	UES103	P	RAK	TUESDAY	3	09:40:00	11:20:00	\N
530	\N	1A3A	E311	UES013	T	\N	WEDNESDAY	3	09:40:00	10:30:00	\N
531	\N	1A3B	T302	UMA022	T	ANK	WEDNESDAY	3	09:40:00	10:30:00	\N
538	\N	1A3A	E311	UMA022	T	ANJ	WEDNESDAY	4	10:30:00	11:20:00	\N
539	\N	1A3B	T302	UES013	T	\N	WEDNESDAY	4	10:30:00	11:20:00	\N
518	\N	1A3E	L008	UES103	P	VAA	TUESDAY	3	09:40:00	11:20:00	\N
519	\N	1A3F	L010	UES103	P	ISH-RA	TUESDAY	3	09:40:00	11:20:00	\N
546	\N	1A3E	E311	UES013	T	\N	WEDNESDAY	10	15:30:00	16:20:00	\N
547	\N	1A3F	T302	UMA022	T	TA16	WEDNESDAY	10	15:30:00	16:20:00	\N
548	\N	1A3E	E311	UMA022	T	TA15	WEDNESDAY	11	16:20:00	17:10:00	\N
549	\N	1A3F	T302	UES013	T	\N	WEDNESDAY	11	16:20:00	17:10:00	\N
520	\N	1A3B	L103	UES103	P	VBH-RA	TUESDAY	5	11:20:00	13:00:00	\N
521	\N	1A3C	L102	UES103	P	RCH-RA	TUESDAY	5	11:20:00	13:00:00	\N
597	\N	1A4B	H222	UES013	P	TA12	WEDNESDAY	5	11:20:00	13:00:00	Second Week
542	\N	1A3E	B105	UES013	P	JSK	WEDNESDAY	8	13:50:00	15:30:00	First Week
596	\N	1A4B	C201	UES013	P	\N	WEDNESDAY	5	11:20:00	13:00:00	First Week
543	\N	1A3E	H221	UES013	P	PBK	WEDNESDAY	8	13:50:00	15:30:00	Second Week
544	\N	1A3F	C201	UES013	P	AAR	WEDNESDAY	8	13:50:00	15:30:00	First Week
582	\N	1A4D	C201	UES013	P	\N	TUESDAY	8	13:50:00	15:30:00	First Week
545	\N	1A3F	H222	UES013	P	MBK	WEDNESDAY	8	13:50:00	15:30:00	Second Week
524	\N	1A3A	L007	UES103	P	HRS	TUESDAY	10	15:30:00	17:10:00	\N
525	\N	1A3D	G114	UCB009	P	SNS	TUESDAY	10	15:30:00	17:10:00	\N
526	\N	1A3E	G141	UCB009	P	DAV	TUESDAY	10	15:30:00	17:10:00	\N
527	\N	1A3F	G253A	UCB009	P	VT	TUESDAY	10	15:30:00	17:10:00	\N
578	\N	1A4A	E311	UES013	T	MFD	TUESDAY	8	13:50:00	14:40:00	\N
579	\N	1A4B	T302	UMA022	T	TA18	TUESDAY	8	13:50:00	14:40:00	\N
584	\N	1A4A	E311	UMA022	T	TA11	TUESDAY	9	14:40:00	15:30:00	\N
585	\N	1A4B	T302	UES013	T	\N	TUESDAY	9	14:40:00	15:30:00	\N
580	\N	1A4C	B105	UES013	P	HDJ	TUESDAY	8	13:50:00	15:30:00	First Week
581	\N	1A4C	H221	UES013	P	MBD	TUESDAY	8	13:50:00	15:30:00	Second Week
583	\N	1A4D	H222	UES013	P	TA13	TUESDAY	8	13:50:00	15:30:00	Second Week
594	\N	1A4A	B105	UES013	P	AAR	WEDNESDAY	5	11:20:00	13:00:00	First Week
595	\N	1A4A	H221	UES013	P	MBD	WEDNESDAY	5	11:20:00	13:00:00	Second Week
557	1A4	\N	LP102	UEN008	L	NJ	MONDAY	5	11:20:00	12:10:00	\N
558	1A4	\N	LP102	UES013	L	UKS	MONDAY	6	12:10:00	13:00:00	\N
559	1A4	\N	LT102	UCB009	L	DAV	MONDAY	12	17:10:00	18:00:00	\N
560	1A4	\N	LT102	UMA022	L	MUK	MONDAY	13	18:00:00	18:50:00	\N
522	1A3	\N	LP101	UMA022	L	MG	TUESDAY	8	13:50:00	14:40:00	\N
523	1A3	\N	LP101	UES013	L	AAR	TUESDAY	9	14:40:00	15:30:00	\N
586	1A4	\N	LP102	UCB009	L	VLX	TUESDAY	10	15:30:00	16:20:00	\N
587	1A4	\N	LP102	UES103	L	PCH	TUESDAY	11	16:20:00	17:10:00	\N
528	1A3	\N	LT102	UES103	L	HSP	TUESDAY	12	17:10:00	18:00:00	\N
588	1A4	\N	LT102	UES103	L	HSP	TUESDAY	12	17:10:00	18:00:00	\N
529	1A3	\N	LT102	UCB009	L	DAV	TUESDAY	13	18:00:00	18:50:00	\N
590	1A4	\N	LP102	UMA022	L	AKJ	WEDNESDAY	1	08:00:00	08:50:00	\N
591	1A4	\N	LP102	UES013	L	UKS	WEDNESDAY	2	08:50:00	09:40:00	\N
592	1A4	\N	LP102	UES103	L	PCH	WEDNESDAY	3	09:40:00	10:30:00	\N
593	1A4	\N	LP102	UCB009	L	VLX	WEDNESDAY	4	10:30:00	11:20:00	\N
540	1A3	\N	LP101	UES103	L	VVA	WEDNESDAY	5	11:20:00	12:10:00	\N
541	1A3	\N	LP101	UEN008	L	ADH	WEDNESDAY	6	12:10:00	13:00:00	\N
550	1A3	\N	LT102	UMA022	L	MUK	WEDNESDAY	12	17:10:00	18:00:00	\N
573	1A4	\N	LP102	UEN008	L	NJ	THURSDAY	7	13:00:00	13:50:00	\N
574	1A4	\N	LP102	UMA022	L	AKJ	THURSDAY	8	13:50:00	14:40:00	\N
575	1A4	\N	LP102	UES013	L	UKS	THURSDAY	9	14:40:00	15:30:00	\N
576	1A4	\N	LT102	UCB009	L	DAV	THURSDAY	12	17:10:00	18:00:00	\N
577	1A4	\N	LT102	UMA022	L	MUK	THURSDAY	13	18:00:00	18:50:00	\N
552	1A4	\N	LP102	UES103	L	PCH	FRIDAY	5	11:20:00	12:10:00	\N
553	1A4	\N	LP102	UMA022	L	AKJ	FRIDAY	6	12:10:00	13:00:00	\N
554	1A4	\N	LT102	UES013	L	AKS	FRIDAY	12	17:10:00	18:00:00	\N
555	1A4	\N	LT102	UES103	L	HSP	FRIDAY	13	18:00:00	18:50:00	\N
561	1A4	\N	LT101	UES013	L	AKS	SATURDAY	4	10:30:00	11:20:00	\N
562	1A4	\N	LT101	UES013	L	AKS	SATURDAY	5	11:20:00	12:10:00	\N
598	\N	1A4C	E311	UES013	T	\N	WEDNESDAY	5	11:20:00	12:10:00	\N
599	\N	1A4D	T302	UMA022	T	TA18	WEDNESDAY	5	11:20:00	12:10:00	\N
600	\N	1A4C	E311	UMA022	T	TA17	WEDNESDAY	6	12:10:00	13:00:00	\N
601	\N	1A4D	T302	UES013	T	\N	WEDNESDAY	6	12:10:00	13:00:00	\N
602	\N	1A4E	E311	UMA022	T	MG	WEDNESDAY	8	13:50:00	14:40:00	\N
603	\N	1A4E	E311	UES013	T	\N	WEDNESDAY	9	14:40:00	15:30:00	\N
610	\N	1A5A	G114	UCB009	P	MNC	FRIDAY	3	09:40:00	11:20:00	\N
611	\N	1A5B	G141	UCB009	P	TA46	FRIDAY	3	09:40:00	11:20:00	\N
612	\N	1A5C	G253	UCB009	P	TA12	FRIDAY	3	09:40:00	11:20:00	\N
613	\N	1A5D	L007	UES103	P	HRS	FRIDAY	3	09:40:00	11:20:00	\N
614	\N	1A5E	L008	UES103	P	ISH-RA	FRIDAY	3	09:40:00	11:20:00	\N
615	\N	1A5A	L007	UES103	P	VAA	FRIDAY	5	11:20:00	13:00:00	\N
616	\N	1A5B	L008	UES103	P	KVT-RA	FRIDAY	5	11:20:00	13:00:00	\N
617	\N	1A5D	G114	UCB009	P	MIL	FRIDAY	5	11:20:00	13:00:00	\N
624	\N	1A5A	E311	UES013	T	AMK2	MONDAY	8	13:50:00	14:40:00	\N
625	\N	1A5B	T302	UMA022	T	TA20	MONDAY	8	13:50:00	14:40:00	\N
628	\N	1A5A	E311	UMA022	T	TA18	MONDAY	9	14:40:00	15:30:00	\N
629	\N	1A5B	T302	UES013	T	\N	MONDAY	9	14:40:00	15:30:00	\N
618	\N	1A5E	G141	UCB009	P	BG	FRIDAY	5	11:20:00	13:00:00	\N
619	\N	1A5C	L007	UES103	P	SUJ	FRIDAY	8	13:50:00	15:30:00	\N
626	\N	1A5C	B105	UES013	P	\N	MONDAY	8	13:50:00	15:30:00	First Week
638	\N	1A5E	E311	UMA022	T	TA21	THURSDAY	1	08:00:00	08:50:00	\N
639	\N	1A5E	E311	UES013	T	\N	THURSDAY	2	08:50:00	09:40:00	\N
604	\N	1A4E	B105	UES013	P	\N	WEDNESDAY	10	15:30:00	17:10:00	First Week
670	\N	1A6C	L007	UES103	P	BDK-RA	FRIDAY	10	15:30:00	17:10:00	\N
671	\N	1A6D	L008	UES103	P	KVT-RA	FRIDAY	10	15:30:00	17:10:00	\N
627	\N	1A5C	H221	UES013	P	YT	MONDAY	8	13:50:00	15:30:00	Second Week
605	\N	1A4E	H221	UES013	P	PAW	WEDNESDAY	10	15:30:00	17:10:00	Second Week
646	\N	1A5C	E311	UES013	T	UKS	TUESDAY	3	09:40:00	10:30:00	\N
647	\N	1A5D	E110	UMA022	T	TA21	TUESDAY	3	09:40:00	10:30:00	\N
648	\N	1A5C	E311	UMA022	T	TA20	TUESDAY	4	10:30:00	11:20:00	\N
649	\N	1A5D	E110	UES013	T	JSK	TUESDAY	4	10:30:00	11:20:00	\N
669	\N	1A6A	E311	UES013	T	SHT	FRIDAY	10	15:30:00	16:20:00	\N
672	\N	1A6E	T302	UMA022	T	TA23	FRIDAY	10	15:30:00	16:20:00	\N
673	\N	1A6A	E311	UMA022	T	TA21	FRIDAY	11	16:20:00	17:10:00	\N
674	\N	1A6E	T302	UES013	T	TA13	FRIDAY	11	16:20:00	17:10:00	\N
623	1A5	\N	LP102	UES013	L	AMK-2	MONDAY	3	09:40:00	10:30:00	\N
677	1A6	\N	LP102	UEN008	L	ADH	MONDAY	7	13:00:00	13:50:00	\N
678	1A6	\N	LP102	UMA022	L	SMC	MONDAY	8	13:50:00	14:40:00	\N
679	1A6	\N	LP102	UCB009	L	MIL	MONDAY	9	14:40:00	15:30:00	\N
630	1A5	\N	LT102	UCB009	L	DAV	MONDAY	12	17:10:00	18:00:00	\N
680	1A6	\N	LT102	UCB009	L	DAV	MONDAY	12	17:10:00	18:00:00	\N
631	1A5	\N	LT102	UMA022	L	MUK	MONDAY	13	18:00:00	18:50:00	\N
650	1A5	\N	LP102	UEN008	L	ANP	TUESDAY	7	13:00:00	13:50:00	\N
651	1A5	\N	LP102	UMA022	L	SS	TUESDAY	8	13:50:00	14:40:00	\N
652	1A5	\N	LP102	UES013	L	AMK-2	TUESDAY	9	14:40:00	15:30:00	\N
653	1A5	\N	LT102	UES103	L	HSP	TUESDAY	12	17:10:00	18:00:00	\N
654	1A5	\N	LT102	UCB009	L	DAV	TUESDAY	13	18:00:00	18:50:00	\N
659	1A5	\N	LP102	UES103	L	RAK	WEDNESDAY	9	14:40:00	15:30:00	\N
660	1A5	\N	LP102	UCB009	L	RKD	WEDNESDAY	10	15:30:00	16:20:00	\N
661	1A5	\N	LP102	UES013	L	AMK-2	WEDNESDAY	11	16:20:00	17:10:00	\N
606	1A4	\N	LT102	UMA022	L	MUK	WEDNESDAY	12	17:10:00	18:00:00	\N
662	1A5	\N	LT102	UMA022	L	MUK	WEDNESDAY	12	17:10:00	18:00:00	\N
663	1A5	\N	LT102	UES103	L	HSP	WEDNESDAY	13	18:00:00	18:50:00	\N
640	1A5	\N	LP102	UEN008	L	ANP	THURSDAY	3	09:40:00	10:30:00	\N
641	1A5	\N	LP102	UES103	L	RAK	THURSDAY	4	10:30:00	11:20:00	\N
642	1A5	\N	LP102	UMA022	L	SS	THURSDAY	5	11:20:00	12:10:00	\N
643	1A5	\N	LP102	UCB009	L	RKD	THURSDAY	6	12:10:00	13:00:00	\N
644	1A5	\N	LT102	UCB009	L	DAV	THURSDAY	12	17:10:00	18:00:00	\N
645	1A5	\N	LT102	UMA022	L	MUK	THURSDAY	13	18:00:00	18:50:00	\N
608	1A5	\N	LP102	UES103	L	RAK	FRIDAY	1	08:00:00	08:50:00	\N
609	1A5	\N	LP102	UCB008	L	RKD	FRIDAY	2	08:50:00	09:40:00	\N
666	1A6	\N	LP102	UES103	L	HRS	FRIDAY	7	13:00:00	13:50:00	\N
667	1A6	\N	LP102	UES013	L	SHT	FRIDAY	8	13:50:00	14:40:00	\N
668	1A6	\N	LP102	UCB009	L	MIL	FRIDAY	9	14:40:00	15:30:00	\N
620	1A5	\N	LT102	UES013	L	AKS	FRIDAY	12	17:10:00	18:00:00	\N
675	1A6	\N	LT103	UES013	L	SVG	FRIDAY	12	17:10:00	18:00:00	\N
621	1A5	\N	LT102	UES103	L	HSP	FRIDAY	13	18:00:00	18:50:00	\N
676	1A6	\N	LT102	UES103	L	HSP	FRIDAY	13	18:00:00	18:50:00	\N
632	1A5	\N	LT101	UES013	L	AKS	SATURDAY	4	10:30:00	11:20:00	\N
682	1A6	\N	LT102	UES013	L	SVG	SATURDAY	4	10:30:00	11:20:00	\N
633	1A5	\N	LT101	UES013	L	AKS	SATURDAY	5	11:20:00	12:10:00	\N
80	\N	1X2C	H221	UES013	P	\N	TUESDAY	1	08:00:00	09:40:00	Second Week
686	\N	1A6A	G253A	UCB009	P	TA31	THURSDAY	3	09:40:00	11:20:00	\N
690	\N	1A6D	H222	UES013	P	SKS	THURSDAY	3	09:40:00	11:20:00	First Week
687	\N	1A6B	E311	UMA022	T	TA20	THURSDAY	3	09:40:00	10:30:00	\N
692	\N	1A6B	E311	UES013	T	TA16	THURSDAY	4	10:30:00	11:20:00	\N
691	\N	1A6D	C201	UES013	P	PK	THURSDAY	3	09:40:00	11:20:00	Second Week
693	\N	1A6A	H221	UES013	P	TA7	THURSDAY	5	11:20:00	13:00:00	First Week
694	\N	1A6A	H221	UES013	P	\N	THURSDAY	5	11:20:00	13:00:00	Second Week
738	\N	1A7E	H222	UES013	P	TA11	MONDAY	8	13:50:00	15:30:00	Second Week
705	\N	1A6C	E311	UES013	T	TA13	TUESDAY	10	15:30:00	16:20:00	\N
706	\N	1A6D	T302	UMA022	T	TA11	TUESDAY	10	15:30:00	16:20:00	\N
709	\N	1A6C	E311	UMA022	T	TA21	TUESDAY	11	16:20:00	17:10:00	\N
710	\N	1A6D	T302	UES013	T	TA15	TUESDAY	11	16:20:00	17:10:00	\N
734	\N	1A7A	B105	UES013	P	\N	MONDAY	5	11:20:00	13:00:00	Second Week
735	\N	1A7B	C201	UES013	P	\N	MONDAY	5	11:20:00	13:00:00	First Week
707	\N	1A6E	H222	UES013	P	SHT	TUESDAY	10	15:30:00	17:10:00	First Week
695	\N	1A6C	G114	UCB009	P	TA35	THURSDAY	8	13:50:00	15:30:00	\N
696	\N	1A6D	G141	UCB009	P	TA22	THURSDAY	8	13:50:00	15:30:00	\N
697	\N	1A6E	G253A	UCB009	P	TA32	THURSDAY	8	13:50:00	15:30:00	\N
720	\N	1A7A	E311	UES013	T	\N	FRIDAY	1	08:00:00	08:50:00	\N
721	\N	1A7B	T302	UMA022	T	TA24	FRIDAY	1	08:00:00	08:50:00	\N
725	\N	1A7A	E311	UMA022	T	TA23	FRIDAY	2	08:50:00	09:40:00	\N
726	\N	1A7B	T302	UES013	T	UKS	FRIDAY	2	08:50:00	09:40:00	\N
737	\N	1A7E	C201	UES013	P	\N	MONDAY	8	13:50:00	15:30:00	First Week
688	\N	1A6C	H221	UES013	P	SHT	THURSDAY	3	09:40:00	11:20:00	First Week
755	\N	1A7D	L007	UES103	P	\N	THURSDAY	8	13:50:00	15:30:00	\N
756	\N	1A7E	L008	UES103	P	\N	THURSDAY	8	13:50:00	15:30:00	\N
698	\N	1A6E	L010	UES103	P	RCH-RA	THURSDAY	10	15:30:00	17:10:00	\N
689	\N	1A6C	B105	UES013	P	HDJ	THURSDAY	3	09:40:00	11:20:00	Second Week
708	\N	1A6E	H222	UES013	P	\N	TUESDAY	10	15:30:00	17:10:00	Second Week
733	\N	1A7A	B105	UES013	P	HDJ	MONDAY	5	11:20:00	13:00:00	First Week
736	\N	1A7B	H222	UES013	P	TA2	MONDAY	5	11:20:00	13:00:00	Second Week
753	\N	1A7E	E311	UES013	T	AAR	THURSDAY	5	11:20:00	12:10:00	\N
754	\N	1A7E	E311	UMA022	T	TA11	THURSDAY	6	12:10:00	13:00:00	\N
761	\N	1A7C	T302	UES013	T	\N	TUESDAY	5	11:20:00	12:10:00	\N
762	\N	1A7D	E311	UMA022	T	TA20	TUESDAY	5	11:20:00	12:10:00	\N
763	\N	1A7C	T302	UMA022	T	ANU	TUESDAY	6	12:10:00	13:00:00	\N
764	\N	1A7D	E311	UES013	T	AAR	TUESDAY	6	12:10:00	13:00:00	\N
740	1A7	\N	LP102	UES103	L	SUJ	MONDAY	11	16:20:00	17:10:00	\N
741	1A7	\N	LT102	UCB009	L	DAV	MONDAY	12	17:10:00	18:00:00	\N
742	1A7	\N	LT102	UMA022	L	MUK	MONDAY	13	18:00:00	18:50:00	\N
759	1A7	\N	LP102	UES103	L	SUJ	TUESDAY	1	08:00:00	08:50:00	\N
760	1A7	\N	LP102	UCB009	L	VT	TUESDAY	2	08:50:00	09:40:00	\N
701	1A6	\N	LP102	UES013	L	SHT	TUESDAY	3	09:40:00	10:30:00	\N
702	1A6	\N	LP102	UES103	L	HRS	TUESDAY	4	10:30:00	11:20:00	\N
703	1A6	\N	LP102	UEN008	L	ADH	TUESDAY	5	11:20:00	12:10:00	\N
704	1A6	\N	LP102	UCB009	L	MIL	TUESDAY	6	12:10:00	13:00:00	\N
711	1A6	\N	LT102	UES103	L	HSP	TUESDAY	12	17:10:00	18:00:00	\N
765	1A7	\N	LT102	UES103	L	HSP	TUESDAY	12	17:10:00	18:00:00	\N
766	1A7	\N	LT102	UCB009	L	DAV	TUESDAY	13	18:00:00	18:50:00	\N
716	1A6	\N	LP102	UMA022	L	SMC	WEDNESDAY	5	11:20:00	12:10:00	\N
717	1A6	\N	LP102	UES103	L	SHT	WEDNESDAY	6	12:10:00	13:00:00	\N
718	1A6	\N	LT102	UMA022	L	MUK	WEDNESDAY	12	17:10:00	18:00:00	\N
719	1A6	\N	LT102	UES103	L	HSP	WEDNESDAY	13	18:00:00	18:50:00	\N
684	1A6	\N	LP102	UES013	L	SES	THURSDAY	1	08:00:00	08:50:00	\N
745	1A7	\N	LP103	UMA022	L	ANU	THURSDAY	1	08:00:00	08:50:00	\N
685	1A6	\N	LP102	UMA022	L	SMC	THURSDAY	2	08:50:00	09:40:00	\N
746	1A7	\N	LP103	UES103	L	SUJ	THURSDAY	2	08:50:00	09:40:00	\N
747	1A7	\N	LP103	UES013	L	SSK	THURSDAY	3	09:40:00	10:30:00	\N
748	1A7	\N	LP103	UEN008	L	NJ	THURSDAY	4	10:30:00	11:20:00	\N
699	1A6	\N	LT102	UCB009	L	DAV	THURSDAY	12	17:10:00	18:00:00	\N
757	1A7	\N	LT102	UCB009	L	DAV	THURSDAY	12	17:10:00	18:00:00	\N
700	1A6	\N	LT102	UMA022	L	MUK	THURSDAY	13	18:00:00	18:50:00	\N
727	1A7	\N	LP103	UMA022	L	ANU	FRIDAY	3	09:40:00	10:30:00	\N
728	1A7	\N	LP103	UES013	L	SSK	FRIDAY	4	10:30:00	11:20:00	\N
729	1A7	\N	LP103	UEN008	L	NJ	FRIDAY	5	11:20:00	12:10:00	\N
730	1A7	\N	LP103	UCB009	L	VT	FRIDAY	6	12:10:00	13:00:00	\N
731	1A7	\N	LT102	UES013	L	AKS	FRIDAY	12	17:10:00	18:00:00	\N
732	1A7	\N	LT102	UES103	L	HSP	FRIDAY	13	18:00:00	18:50:00	\N
743	1A7	\N	LT101	UES013	L	AKS	SATURDAY	4	10:30:00	11:20:00	\N
683	1A6	\N	LT102	UES013	L	SVG	SATURDAY	5	11:20:00	12:10:00	\N
744	1A7	\N	LT101	UES013	L	AKS	SATURDAY	5	11:20:00	12:10:00	\N
826	\N	1A8E	L003	UES103	P	BDK-RA	WEDNESDAY	3	09:40:00	11:20:00	\N
819	\N	1A8A	L007	UES103	P	KNK-RA	TUESDAY	5	11:20:00	13:00:00	\N
820	\N	1A8B	L008	UES103	P	ISH-RA	TUESDAY	5	11:20:00	13:00:00	\N
821	\N	1A8C	L010	UES103	P	RCH-RA	TUESDAY	5	11:20:00	13:00:00	\N
822	\N	1A8D	G114	UCB009	P	MRP	TUESDAY	5	11:20:00	13:00:00	\N
782	\N	1A8A	E310	UES013	T	TA16	FRIDAY	5	11:20:00	12:10:00	\N
783	\N	1A8D	E304	UES013	T	TA12	FRIDAY	5	11:20:00	12:10:00	\N
784	\N	1A8A	E310	UMA022	T	TA23	FRIDAY	6	12:10:00	13:00:00	\N
785	\N	1A8D	E304	UMA022	T	TA24	FRIDAY	6	12:10:00	13:00:00	\N
823	\N	1A8E	G141	UCB009	P	PV	TUESDAY	5	11:20:00	13:00:00	\N
835	\N	1A9D	B105	UES013	P	\N	FRIDAY	5	11:20:00	13:00:00	First Week
787	\N	1A8E	B105	UES013	P	JSK	FRIDAY	8	13:50:00	15:30:00	Second Week
795	\N	1A8B	H222	UES013	P	TA11	MONDAY	8	13:50:00	15:30:00	First Week
794	\N	1A8A	H221	UES013	P	\N	MONDAY	8	13:50:00	15:30:00	Second Week
797	\N	1A8C	H221	UES013	P	TA7	MONDAY	10	15:30:00	17:10:00	First Week
796	\N	1A8B	H222	UES013	P	\N	MONDAY	8	13:50:00	15:30:00	Second Week
771	\N	1A7A	G114	UCB009	P	SBA	WEDNESDAY	10	15:30:00	17:10:00	\N
805	\N	1A8B	E304	UES013	T	TA11	THURSDAY	5	11:20:00	12:10:00	\N
806	\N	1A8C	E305	UMA022	T	TA23	THURSDAY	5	11:20:00	12:10:00	\N
807	\N	1A8B	E304	UMA022	T	TA24	THURSDAY	6	12:10:00	13:00:00	\N
808	\N	1A8C	E305	UES013	T	TA11	THURSDAY	6	12:10:00	13:00:00	\N
809	\N	1A8E	E305	UES013	T	TA11	THURSDAY	8	13:50:00	14:40:00	\N
810	\N	1A8E	E304	UMA022	T	TA24	THURSDAY	9	14:40:00	15:30:00	\N
772	\N	1A7B	G141	UCB009	P	TA30	WEDNESDAY	10	15:30:00	17:10:00	\N
773	\N	1A7C	G253A	UCB009	P	TA33	WEDNESDAY	10	15:30:00	17:10:00	\N
798	\N	1A8C	B105	UES013	P	AJK	MONDAY	10	15:30:00	17:10:00	Second Week
799	\N	1A8D	H222	UES013	P	TA8	MONDAY	10	15:30:00	17:10:00	First Week
800	\N	1A8D	C201	UES013	P	AMK2	MONDAY	10	15:30:00	17:10:00	Second Week
81	\N	1X2D	H222	UES013	P	TA2	TUESDAY	1	08:00:00	09:40:00	First Week
793	\N	1A8A	H221	UES013	P	YT	MONDAY	8	13:50:00	15:30:00	First Week
786	\N	1A8E	H221	UES013	P	YT	FRIDAY	8	13:50:00	15:30:00	First Week
833	\N	1A9E	E305	UES013	T	\N	FRIDAY	3	09:40:00	10:30:00	\N
834	\N	1A9E	E305	UMA022	T	TA25	FRIDAY	4	10:30:00	11:20:00	\N
841	\N	1A9B	E305	UES013	T	JSK	MONDAY	3	09:40:00	10:30:00	\N
842	\N	1A9B	E305	UMA022	T	TA18	MONDAY	4	10:30:00	11:20:00	\N
790	1A8	\N	LP103	UCB009	L	SNS	MONDAY	4	10:30:00	11:20:00	\N
791	1A8	\N	LP103	UMA022	L	SS	MONDAY	5	11:20:00	12:10:00	\N
843	1A9	\N	LP103	UMA022	L	PKV	MONDAY	7	13:00:00	13:50:00	\N
844	1A9	\N	LP103	UES103	L	HRS	MONDAY	8	13:50:00	14:40:00	\N
845	1A9	\N	LP103	UCB009	L	DAV	MONDAY	9	14:40:00	15:30:00	\N
846	1A9	\N	LP103	UES013	L	HDJ	MONDAY	10	15:30:00	16:20:00	\N
801	1A8	\N	LT102	UCB009	L	DAV	MONDAY	12	17:10:00	18:00:00	\N
847	1A9	\N	LT102	UCB009	L	DAV	MONDAY	12	17:10:00	18:00:00	\N
802	1A8	\N	LT102	UMA022	L	MUK	MONDAY	13	18:00:00	18:50:00	\N
848	1A9	\N	LT102	UMA022	L	MUK	MONDAY	13	18:00:00	18:50:00	\N
815	1A8	\N	LP103	UES013	L	YT	TUESDAY	1	08:00:00	08:50:00	\N
816	1A8	\N	LP103	UMA022	L	SS	TUESDAY	2	08:50:00	09:40:00	\N
817	1A8	\N	LP103	UCB009	L	SNS	TUESDAY	3	09:40:00	10:30:00	\N
818	1A8	\N	LP103	UES103	L	SUJ	TUESDAY	4	10:30:00	11:20:00	\N
824	1A8	\N	LT102	UES103	L	HSP	TUESDAY	12	17:10:00	18:00:00	\N
825	1A8	\N	LT102	UCB009	L	DAV	TUESDAY	13	18:00:00	18:50:00	\N
827	1A8	\N	LP103	UEN008	L	SV	WEDNESDAY	7	13:00:00	13:50:00	\N
770	1A7	\N	LP102	UMA022	L	ANU	WEDNESDAY	8	13:50:00	14:40:00	\N
828	1A8	\N	LP103	UES013	L	YT	WEDNESDAY	8	13:50:00	14:40:00	\N
829	1A8	\N	LP103	UMA022	L	SS	WEDNESDAY	9	14:40:00	15:30:00	\N
774	1A7	\N	LT102	UMA022	L	MUK	WEDNESDAY	12	17:10:00	18:00:00	\N
830	1A8	\N	LT102	UMA022	L	MUK	WEDNESDAY	12	17:10:00	18:00:00	\N
775	1A7	\N	LT102	UES103	L	HSP	WEDNESDAY	13	18:00:00	18:50:00	\N
831	1A8	\N	LT102	UES103	L	HSP	WEDNESDAY	13	18:00:00	18:50:00	\N
811	1A8	\N	LP102	UCB009	L	SNS	THURSDAY	10	15:30:00	16:20:00	\N
812	1A8	\N	LP102	UES103	L	ANS	THURSDAY	11	16:20:00	17:10:00	\N
813	1A8	\N	LT102	UCB009	L	DAV	THURSDAY	12	17:10:00	18:00:00	\N
814	1A8	\N	LT102	UMA022	L	MUK	THURSDAY	13	18:00:00	18:50:00	\N
832	1A9	\N	LP103	UMA022	L	PKV	FRIDAY	2	08:50:00	09:40:00	\N
780	1A8	\N	LP102	UES013	L	YT	FRIDAY	3	09:40:00	10:30:00	\N
788	1A8	\N	LT103	UES013	L	SVG	FRIDAY	12	17:10:00	18:00:00	\N
839	1A9	\N	LT102	UES013	L	AKS	FRIDAY	12	17:10:00	18:00:00	\N
789	1A8	\N	LT102	UES103	L	HSP	FRIDAY	13	18:00:00	18:50:00	\N
840	1A9	\N	LT102	UES103	L	HSP	FRIDAY	13	18:00:00	18:50:00	\N
803	1A8	\N	LT102	UES013	L	SVG	SATURDAY	4	10:30:00	11:20:00	\N
849	1A9	\N	LT101	UES013	L	AKS	SATURDAY	4	10:30:00	11:20:00	\N
804	1A8	\N	LT102	UES013	L	SVG	SATURDAY	5	11:20:00	12:10:00	\N
850	1A9	\N	LT101	UES013	L	AKS	SATURDAY	5	11:20:00	12:10:00	\N
82	\N	1X2D	H222	UES013	P	\N	TUESDAY	1	08:00:00	09:40:00	Second Week
879	\N	1A9A	L007	UES103	P	PCH	WEDNESDAY	5	11:20:00	13:00:00	\N
880	\N	1A9B	L008	UES103	P	RAK	WEDNESDAY	5	11:20:00	13:00:00	\N
882	\N	1A9D	G114	UCB009	P	TA22	WEDNESDAY	5	11:20:00	13:00:00	\N
883	\N	1A9E	G141	UCB009	P	TA8	WEDNESDAY	5	11:20:00	13:00:00	\N
865	\N	1A9A	E305	UES013	T	\N	TUESDAY	3	09:40:00	10:30:00	\N
866	\N	1A9A	E305	UMA022	T	TA25	TUESDAY	4	10:30:00	11:20:00	\N
892	\N	1B1E	B109	UHU003	P	DKS	FRIDAY	5	11:20:00	13:00:00	\N
869	\N	1A9D	E304	UMA022	T	TA25	TUESDAY	9	14:40:00	15:30:00	\N
872	\N	1A9D	E304	UES013	T	\N	TUESDAY	10	15:30:00	16:20:00	\N
913	\N	1B1F	B109	UHU003	P	SAL	MONDAY	5	11:20:00	13:00:00	\N
885	\N	1A9C	L007	UES103	P	RCH-RA	WEDNESDAY	8	13:50:00	15:30:00	\N
894	\N	1B1C	D101	UES101	P	RBD	FRIDAY	8	13:50:00	15:30:00	\N
895	\N	1B1D	D102	UES101	P	NDS	FRIDAY	8	13:50:00	15:30:00	\N
897	\N	1B1G	G325	UPH013	P	\N	FRIDAY	8	13:50:00	15:30:00	\N
858	\N	1A9A	G114	UCB009	P	MRP	THURSDAY	10	15:30:00	17:10:00	\N
881	\N	1A9C	E304	UES013	T	\N	WEDNESDAY	5	11:20:00	12:10:00	\N
884	\N	1A9C	E304	UMA022	T	SS	WEDNESDAY	6	12:10:00	13:00:00	\N
859	\N	1A9B	G141	UCB009	P	TA6	THURSDAY	10	15:30:00	17:10:00	\N
860	\N	1A9C	G253A	UCB009	P	TA27	THURSDAY	10	15:30:00	17:10:00	\N
861	\N	1A9D	L007	UES103	P	VAA	THURSDAY	10	15:30:00	17:10:00	\N
862	\N	1A9E	L008	UES103	P	BDK-RA	THURSDAY	10	15:30:00	17:10:00	\N
871	\N	1A9A	C201	UES013	P	\N	TUESDAY	10	15:30:00	17:10:00	Second Week
893	\N	1B1B	T302	UPH013	T	\N	FRIDAY	8	13:50:00	14:40:00	\N
896	\N	1B1F	F311	UES101	T	\N	FRIDAY	8	13:50:00	14:40:00	\N
898	\N	1B1H	E312	UMA023	T	TA4	FRIDAY	8	13:50:00	14:40:00	\N
899	\N	1B1A	T101	UPH013	T	\N	FRIDAY	9	14:40:00	15:30:00	\N
900	\N	1B1B	T303	UMA023	T	TA2	FRIDAY	9	14:40:00	15:30:00	\N
901	\N	1B1H	T302	UPH013	T	\N	FRIDAY	9	14:40:00	15:30:00	\N
902	1B1	\N	\N	PWS	L	\N	FRIDAY	9	14:40:00	15:30:00	\N
903	\N	1B1A	T101	UMA023	T	TA4	FRIDAY	10	15:30:00	16:20:00	\N
904	\N	1B1C	T303	UMA023	T	AKP	FRIDAY	10	15:30:00	16:20:00	\N
906	1B1	\N	G325	UPH013	L	\N	FRIDAY	11	16:20:00	17:10:00	\N
905	\N	1B1H	G312	UPH013	P	\N	FRIDAY	10	15:30:00	17:10:00	\N
917	\N	1B1A	D112	UES101	P	PWS	MONDAY	10	15:30:00	17:10:00	\N
870	\N	1A9A	C201	UES013	P	TA11	TUESDAY	10	15:30:00	17:10:00	First Week
912	\N	1B1A	SHOP	UES102	P	\N	MONDAY	5	11:20:00	13:00:00	Second Week
916	1B1	\N	\N	PKC	L	\N	MONDAY	6	12:10:00	13:00:00	\N
919	\N	1B1C	T302	UPH013	T	\N	MONDAY	10	15:30:00	16:20:00	\N
928	\N	1B1E	F311	UES101	T	\N	THURSDAY	10	15:30:00	16:20:00	\N
929	\N	1B1H	F312	UES101	T	\N	THURSDAY	10	15:30:00	16:20:00	\N
930	\N	1B1H	\N	AM	T	\N	THURSDAY	11	16:20:00	17:10:00	\N
931	1B1	\N	\N	RKY	L	\N	THURSDAY	11	16:20:00	17:10:00	\N
934	\N	1B1F	T302	UPH013	T	\N	TUESDAY	2	08:50:00	09:40:00	\N
868	1A9	\N	LP103	UES013	L	HDJ	TUESDAY	6	12:10:00	13:00:00	\N
873	1A9	\N	LT102	UES103	L	HSP	TUESDAY	12	17:10:00	18:00:00	\N
874	1A9	\N	LT102	UCB009	L	DAV	TUESDAY	13	18:00:00	18:50:00	\N
875	1A9	\N	LP103	UES103	L	HRS	WEDNESDAY	1	08:00:00	08:50:00	\N
876	1A9	\N	LP103	UCB009	L	DAV	WEDNESDAY	2	08:50:00	09:40:00	\N
878	1A9	\N	LP103	UMA022	L	PKV	WEDNESDAY	4	10:30:00	11:20:00	\N
886	1A9	\N	LT102	UMA022	L	MUK	WEDNESDAY	12	17:10:00	18:00:00	\N
887	1A9	\N	LT102	UES103	L	HSP	WEDNESDAY	13	18:00:00	18:50:00	\N
855	1A9	\N	LP103	UEN008	L	DDK	THURSDAY	7	13:00:00	13:50:00	\N
856	1A9	\N	LP103	UES103	L	HRS	THURSDAY	8	13:50:00	14:40:00	\N
857	1A9	\N	LP103	UES013	L	HDJ	THURSDAY	9	14:40:00	15:30:00	\N
863	1A9	\N	LT102	UCB009	L	DAV	THURSDAY	12	17:10:00	18:00:00	\N
864	1A9	\N	LT102	UMA022	L	MUK	THURSDAY	13	18:00:00	18:50:00	\N
909	1B1	\N	LT103	UES102	L	PKC	MONDAY	2	08:50:00	09:40:00	\N
910	1B1	\N	LT103	UMA023	L	JAT	MONDAY	3	09:40:00	10:30:00	\N
911	1B1	\N	LT103	UPH013	L	DPS	MONDAY	4	10:30:00	11:20:00	\N
920	1B1	\N	LT101	UPH013	L	LKB	MONDAY	12	17:10:00	18:00:00	\N
921	1B1	\N	LT101	UES101	L	SBH	MONDAY	13	18:00:00	18:50:00	\N
922	1B1	\N	LT103	UMA023	L	JAT	THURSDAY	7	13:00:00	13:50:00	\N
923	1B1	\N	LT103	UHU003	L	DKS	THURSDAY	8	13:50:00	14:40:00	\N
924	1B1	\N	LT103	UES101	L	DS	THURSDAY	9	14:40:00	15:30:00	\N
932	1B1	\N	LT101	UPH013	L	LKB	THURSDAY	12	17:10:00	18:00:00	\N
933	1B1	\N	LT101	UMA023	L	SSB	THURSDAY	13	18:00:00	18:50:00	\N
889	1B1	\N	LT103	UES101	L	DS	FRIDAY	2	08:50:00	09:40:00	\N
890	1B1	\N	LT103	UPH013	L	DPS	FRIDAY	3	09:40:00	10:30:00	\N
891	1B1	\N	LT103	UMA023	L	JAT	FRIDAY	4	10:30:00	11:20:00	\N
907	1B1	\N	LT101	UES102	L	SAT	FRIDAY	12	17:10:00	18:00:00	\N
908	1B1	\N	LT101	UPH013	L	LKB	FRIDAY	13	18:00:00	18:50:00	\N
941	1B1	\N	G325	UPH013	L	\N	TUESDAY	4	10:30:00	11:20:00	\N
942	\N	1B1A	F311	UES101	T	\N	TUESDAY	5	11:20:00	12:10:00	\N
943	\N	1B1B	F312	UES101	T	\N	TUESDAY	5	11:20:00	12:10:00	\N
949	\N	1B1B	\N	AM	T	\N	TUESDAY	6	12:10:00	13:00:00	\N
950	1B1	\N	\N	PWS	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
164	\N	1G1A	D119	UES101	P	AMR	WEDNESDAY	1	08:00:00	09:40:00	\N
938	\N	1B1D	C309	UHU003	P	\N	TUESDAY	3	09:40:00	11:20:00	\N
939	\N	1B1E	G310	UPH013	P	\N	TUESDAY	3	09:40:00	11:20:00	\N
955	\N	1B1D	F311	UES101	T	\N	WEDNESDAY	1	08:00:00	08:50:00	\N
956	\N	1B1E	T302	UMA023	T	TA3	WEDNESDAY	1	08:00:00	08:50:00	\N
957	\N	1B1E	T302	UPH013	T	\N	WEDNESDAY	2	08:50:00	09:40:00	\N
958	\N	1B1G	E311	UPH013	T	\N	WEDNESDAY	2	08:50:00	09:40:00	\N
959	1B1	\N	\N	NDS	L	\N	WEDNESDAY	2	08:50:00	09:40:00	\N
960	\N	1B1C	F311	UES101	T	\N	WEDNESDAY	3	09:40:00	10:30:00	\N
961	\N	1B1D	T303	UMA023	T	JAT	WEDNESDAY	3	09:40:00	10:30:00	\N
963	\N	1B1G	F312	UES101	T	\N	WEDNESDAY	3	09:40:00	10:30:00	\N
964	\N	1B1D	T303	UPH013	T	DPS	WEDNESDAY	4	10:30:00	11:20:00	\N
965	1B1	\N	\N	RKY	L	\N	WEDNESDAY	4	10:30:00	11:20:00	\N
966	\N	1B1F	T303	UMA023	T	TA10	WEDNESDAY	5	11:20:00	12:10:00	\N
967	\N	1B1G	T303	UMA023	T	TA10	WEDNESDAY	6	12:10:00	13:00:00	\N
968	1B1	\N	\N	.	L	\N	WEDNESDAY	6	12:10:00	13:00:00	\N
962	\N	1B1F	D112	UES101	P	PWS	WEDNESDAY	3	09:40:00	11:20:00	\N
980	\N	1B2A	B109	UHU003	P	\N	FRIDAY	3	09:40:00	11:20:00	\N
971	\N	1B2A	T303	UMA023	T	TA11	FRIDAY	1	08:00:00	08:50:00	\N
977	\N	1B2G	F312	UES101	T	\N	FRIDAY	1	08:00:00	08:50:00	\N
978	\N	1B2F	T303	UMA023	T	TA9	FRIDAY	2	08:50:00	09:40:00	\N
979	1B2	\N	G325	UPH013	L	\N	FRIDAY	2	08:50:00	09:40:00	\N
984	1B2	\N	\N	VJ	L	\N	FRIDAY	4	10:30:00	11:20:00	\N
981	\N	1B2B	G317	UHU003	P	\N	FRIDAY	3	09:40:00	11:20:00	\N
983	\N	1B2H	B223	UHU003	P	\N	FRIDAY	3	09:40:00	11:20:00	\N
999	\N	1B2D	D112	UES101	P	RKY	THURSDAY	3	09:40:00	11:20:00	\N
944	\N	1B1D	G312	UPH013	P	DPS	TUESDAY	5	11:20:00	13:00:00	\N
945	\N	1B1E	D112	UES101	P	RKY	TUESDAY	5	11:20:00	13:00:00	\N
946	\N	1B1F	G310	UPH013	P	MJS	TUESDAY	5	11:20:00	13:00:00	\N
992	\N	1B2A	F311	UES101	T	\N	MONDAY	10	15:30:00	16:20:00	\N
993	\N	1B2B	E312	UPH013	T	\N	MONDAY	10	15:30:00	16:20:00	\N
994	1B2	\N	\N	SBH	L	\N	MONDAY	11	16:20:00	17:10:00	\N
947	\N	1B1G	D102	UES101	P	AVS	TUESDAY	5	11:20:00	13:00:00	\N
948	\N	1B1H	D101	UES101	P	DS	TUESDAY	5	11:20:00	13:00:00	\N
997	\N	1B2D	F311	UES101	T	\N	THURSDAY	1	08:00:00	08:50:00	\N
998	1B2	\N	\N	RKY	L	\N	THURSDAY	2	08:50:00	09:40:00	\N
1002	\N	1B2A	E311	UPH013	T	\N	THURSDAY	9	14:40:00	15:30:00	\N
1003	\N	1B2B	T303	UMA023	T	TA2	THURSDAY	9	14:40:00	15:30:00	\N
1000	\N	1B2E	D102	UES101	P	VK	THURSDAY	8	13:50:00	15:30:00	\N
1001	\N	1B2H	D101	UES101	P	SBH	THURSDAY	8	13:50:00	15:30:00	\N
982	\N	1B2C	SHOP	UES102	P	\N	FRIDAY	3	09:40:00	11:20:00	Second Week
940	\N	1B1F	SHOP	UES102	P	\N	TUESDAY	3	09:40:00	11:20:00	Second Week
1011	\N	1B2C	F311	UES101	T	\N	TUESDAY	1	08:00:00	08:50:00	\N
1012	\N	1B2E	E313	UMA023	T	TA6	TUESDAY	1	08:00:00	08:50:00	\N
1013	\N	1B2E	E312	UPH013	T	\N	TUESDAY	2	08:50:00	09:40:00	\N
1014	\N	1B2F	E311	UPH013	T	\N	TUESDAY	2	08:50:00	09:40:00	\N
1015	1B2	\N	G325	UPH013	L	\N	TUESDAY	2	08:50:00	09:40:00	\N
1017	\N	1B2E	F312	UES101	T	\N	TUESDAY	3	09:40:00	10:30:00	\N
1020	\N	1B2H	T303	UMA023	T	TA7	TUESDAY	3	09:40:00	10:30:00	\N
1021	1B2	\N	G325	UPH013	L	\N	TUESDAY	4	10:30:00	11:20:00	\N
1024	\N	1B2H	T303	UPH013	T	\N	TUESDAY	9	14:40:00	15:30:00	\N
1025	\N	1B2G	T303	UMA023	T	TA9	TUESDAY	10	15:30:00	16:20:00	\N
991	1B2	\N	LT103	UPH013	L	MJS	MONDAY	9	14:40:00	15:30:00	\N
995	1B2	\N	LT101	UPH013	L	LKB	MONDAY	12	17:10:00	18:00:00	\N
996	1B2	\N	LT101	UES101	L	SBH	MONDAY	13	18:00:00	18:50:00	\N
1022	1B2	\N	LT103	UMA023	L	SSB	TUESDAY	5	11:20:00	12:10:00	\N
1023	1B2	\N	LT103	UES101	L	SBH	TUESDAY	6	12:10:00	13:00:00	\N
951	1B1	\N	LT103	UPH013	L	DPS	TUESDAY	10	15:30:00	16:20:00	\N
952	1B1	\N	LT103	UHU003	L	DKS	TUESDAY	11	16:20:00	17:10:00	\N
953	1B1	\N	LT101	UMA023	L	SSB	TUESDAY	12	17:10:00	18:00:00	\N
954	1B1	\N	LT101	UES101	L	SBH	TUESDAY	13	18:00:00	18:50:00	\N
969	1B1	\N	LT101	UMA023	L	SSB	WEDNESDAY	12	17:10:00	18:00:00	\N
970	1B1	\N	LT101	UES102	L	SAT	WEDNESDAY	13	18:00:00	18:50:00	\N
1004	1B2	\N	LT103	UPH013	L	MJS	THURSDAY	10	15:30:00	16:20:00	\N
1005	1B2	\N	LT103	UHU003	L	SAL	THURSDAY	11	16:20:00	17:10:00	\N
1006	1B2	\N	LT101	UPH013	L	LKB	THURSDAY	12	17:10:00	18:00:00	\N
1007	1B2	\N	LT101	UMA023	L	SSB	THURSDAY	13	18:00:00	18:50:00	\N
985	1B2	\N	LT103	UMA023	L	SSB	FRIDAY	5	11:20:00	12:10:00	\N
986	1B2	\N	LT103	UES102	L	VJ	FRIDAY	6	12:10:00	13:00:00	\N
987	1B2	\N	LT101	UES102	L	SAT	FRIDAY	12	17:10:00	18:00:00	\N
1026	\N	1B2H	F312	UES101	T	\N	TUESDAY	10	15:30:00	16:20:00	\N
1027	\N	1B2G	T303	UPH013	T	MJS	TUESDAY	11	16:20:00	17:10:00	\N
1028	1B2	\N	\N	SBH	L	\N	TUESDAY	11	16:20:00	17:10:00	\N
166	\N	1G1D	G325	UPH013	P	\N	WEDNESDAY	1	08:00:00	09:40:00	\N
1060	\N	1B3C	G325	UPH013	P	\N	FRIDAY	3	09:40:00	11:20:00	\N
1061	\N	1B3D	G312	UPH013	P	\N	FRIDAY	3	09:40:00	11:20:00	\N
1034	\N	1B2A	D112	UES101	P	SBH	WEDNESDAY	5	11:20:00	13:00:00	\N
1036	\N	1B2C	B109	UHU003	P	EF	WEDNESDAY	5	11:20:00	13:00:00	\N
1035	\N	1B2B	F311	UES101	T	\N	WEDNESDAY	5	11:20:00	12:10:00	\N
1042	1B2	\N	\N	LAB-1	L	RKR	WEDNESDAY	6	12:10:00	13:00:00	\N
1044	\N	1B2F	F312	UES101	T	\N	WEDNESDAY	8	13:50:00	14:40:00	\N
1045	1B2	\N	\N	RKY	L	\N	WEDNESDAY	9	14:40:00	15:30:00	\N
1046	\N	1B2C	E312	UMA023	T	AKP	WEDNESDAY	10	15:30:00	16:20:00	\N
1047	\N	1B2D	E313	UPH013	T	\N	WEDNESDAY	10	15:30:00	16:20:00	\N
1051	\N	1B2C	E312	UPH013	T	TA14	WEDNESDAY	11	16:20:00	17:10:00	\N
1052	\N	1B2D	E313	UMA023	T	TA10	WEDNESDAY	11	16:20:00	17:10:00	\N
1053	1B2	\N	\N	PCY	L	\N	WEDNESDAY	11	16:20:00	17:10:00	\N
1037	\N	1B2D	G317	UHU003	P	SAL	WEDNESDAY	5	11:20:00	13:00:00	\N
1038	\N	1B2E	B223	UHU003	P	KBJ	WEDNESDAY	5	11:20:00	13:00:00	\N
1058	1B3	\N	G325	UPH013	L	\N	FRIDAY	2	08:50:00	09:40:00	\N
1059	\N	1B3A	E308	UMA023	T	TA13	FRIDAY	3	09:40:00	10:30:00	\N
1062	\N	1B3E	F310	UES101	T	\N	FRIDAY	3	09:40:00	10:30:00	\N
1063	\N	1B3F	F313	UES101	T	\N	FRIDAY	3	09:40:00	10:30:00	\N
1066	\N	1B3A	E308	UPH013	T	\N	FRIDAY	4	10:30:00	11:20:00	\N
1067	1B3	\N	G325	UPH013	L	\N	FRIDAY	4	10:30:00	11:20:00	\N
1068	\N	1B3A	F310	UES101	T	\N	FRIDAY	5	11:20:00	12:10:00	\N
1069	1B3	\N	\N	MNP/AP	L	\N	FRIDAY	6	12:10:00	13:00:00	\N
1039	\N	1B2F	C309	UHU003	P	\N	WEDNESDAY	5	11:20:00	13:00:00	\N
1043	\N	1B2C	D102	UES101	P	RBD	WEDNESDAY	8	13:50:00	15:30:00	\N
1072	\N	1B3B	E311	UPH013	T	\N	MONDAY	2	08:50:00	09:40:00	\N
1073	\N	1B3B	F310	UES101	T	\N	MONDAY	3	09:40:00	10:30:00	\N
1074	\N	1B3C	F311	UES101	T	\N	MONDAY	3	09:40:00	10:30:00	\N
1076	1B3	\N	\N	APC7	L	\N	MONDAY	4	10:30:00	11:20:00	\N
1077	\N	1B3C	E311	UPH013	T	\N	MONDAY	5	11:20:00	12:10:00	\N
1078	\N	1B3E	E312	UPH013	T	\N	MONDAY	5	11:20:00	12:10:00	\N
1080	1B3	\N	APC-5	LAB(CD	L	\N	MONDAY	6	12:10:00	13:00:00	\N
1085	\N	1B3E	E312	UMA023	T	TA10	MONDAY	8	13:50:00	14:40:00	\N
1087	\N	1B3G	T303	UPH013	T	\N	MONDAY	8	13:50:00	14:40:00	\N
1088	\N	1B3G	E312	UMA023	T	TA10	MONDAY	9	14:40:00	15:30:00	\N
1089	1B3	\N	G325	UPH013	L	\N	MONDAY	9	14:40:00	15:30:00	\N
1081	\N	1B3A	B109	UHU003	P	\N	MONDAY	8	13:50:00	15:30:00	\N
1082	\N	1B3B	G317	UHU003	P	\N	MONDAY	8	13:50:00	15:30:00	\N
1083	\N	1B3C	B223	UHU003	P	\N	MONDAY	8	13:50:00	15:30:00	\N
1084	\N	1B3D	C309	UHU003	P	\N	MONDAY	8	13:50:00	15:30:00	\N
1086	\N	1B3F	G312	UPH013	P	\N	MONDAY	8	13:50:00	15:30:00	\N
1048	\N	1B2F	D101	UES101	P	RBD	WEDNESDAY	10	15:30:00	17:10:00	\N
1049	\N	1B2G	G317	UHU003	P	KBJ	WEDNESDAY	10	15:30:00	17:10:00	\N
1097	\N	1B3D	E312	UPH013	T	\N	THURSDAY	4	10:30:00	11:20:00	\N
1098	\N	1B3D	E310	UMA023	T	TA13	THURSDAY	5	11:20:00	12:10:00	\N
1100	\N	1B3H	F312	UES101	T	\N	THURSDAY	5	11:20:00	12:10:00	\N
1101	1B3	\N	\N	LAB-2	L	MJS	THURSDAY	6	12:10:00	13:00:00	\N
1103	\N	1B3G	F310	UES101	T	\N	THURSDAY	10	15:30:00	16:20:00	\N
1104	1B3	\N	\N	APC7	L	\N	THURSDAY	11	16:20:00	17:10:00	\N
1102	\N	1B3E	D119	UES101	P	\N	THURSDAY	10	15:30:00	17:10:00	\N
1050	\N	1B2H	SHOP	UES102	P	\N	WEDNESDAY	10	15:30:00	17:10:00	Second Week
1113	\N	1B3H	T303	UMA023	T	TA38	TUESDAY	5	11:20:00	12:10:00	\N
1091	1B3	\N	LT103	UES102	L	PCY	MONDAY	11	16:20:00	17:10:00	\N
1092	1B3	\N	LT101	UPH013	L	LKB	MONDAY	12	17:10:00	18:00:00	\N
1093	1B3	\N	LT101	UES101	L	SBH	MONDAY	13	18:00:00	18:50:00	\N
1107	1B3	\N	LT103	UPH013	L	DKS	TUESDAY	1	08:00:00	08:50:00	\N
1109	1B3	\N	LT103	UES101	L	MNP	TUESDAY	3	09:40:00	10:30:00	\N
1110	1B3	\N	LT103	UES102	L	PCY	TUESDAY	4	10:30:00	11:20:00	\N
1029	1B2	\N	LT101	UMA023	L	SSB	TUESDAY	12	17:10:00	18:00:00	\N
1030	1B2	\N	LT101	UES101	L	SBH	TUESDAY	13	18:00:00	18:50:00	\N
1031	1B2	\N	LT103	UHU003	L	SAL	WEDNESDAY	2	08:50:00	09:40:00	\N
1032	1B2	\N	LT103	UES101	L	SBH	WEDNESDAY	3	09:40:00	10:30:00	\N
1033	1B2	\N	LT103	UPH013	L	MJS	WEDNESDAY	4	10:30:00	11:20:00	\N
1054	1B2	\N	LT101	UMA023	L	SSB	WEDNESDAY	12	17:10:00	18:00:00	\N
1055	1B2	\N	LT101	UES102	L	SAT	WEDNESDAY	13	18:00:00	18:50:00	\N
1094	1B3	\N	LT103	UMA023	L	LAW	THURSDAY	1	08:00:00	08:50:00	\N
1095	1B3	\N	LT103	UPH013	L	DKS	THURSDAY	2	08:50:00	09:40:00	\N
1096	1B3	\N	LT103	UES101	L	MNP	THURSDAY	3	09:40:00	10:30:00	\N
1106	1B3	\N	LT101	UMA023	L	SSB	THURSDAY	13	18:00:00	18:50:00	\N
1070	1B3	\N	LT101	UES102	L	SAT	FRIDAY	12	17:10:00	18:00:00	\N
1071	1B3	\N	LT101	UPH013	L	LKB	FRIDAY	13	18:00:00	18:50:00	\N
1114	\N	1B3H	T303	UPH013	T	\N	TUESDAY	6	12:10:00	13:00:00	\N
1117	1B3	\N	APC7	LAB(CD	L	\N	TUESDAY	9	14:40:00	15:30:00	\N
1120	\N	1B3B	E312	UMA023	T	TA10	TUESDAY	10	15:30:00	16:20:00	\N
1121	\N	1B3D	F311	UES101	T	\N	TUESDAY	10	15:30:00	16:20:00	\N
1122	\N	1B3C	E312	UMA023	T	TA10	TUESDAY	11	16:20:00	17:10:00	\N
188	\N	1R1B	E108	UHU011	P	PA	THURSDAY	1	08:00:00	09:40:00	\N
1130	\N	1B3D	CED CAD	UES101	P	DAS	WEDNESDAY	3	09:40:00	11:20:00	\N
1171	\N	1B4A	SHOP	UES102	P	\N	THURSDAY	3	09:40:00	11:20:00	Second Week
1127	\N	1B3F	E311	UPH013	T	\N	WEDNESDAY	1	08:00:00	08:50:00	\N
1128	\N	1B3F	E312	UMA023	T	TA3	WEDNESDAY	2	08:50:00	09:40:00	\N
1129	1B3	\N	G325	UPH013	L	\N	WEDNESDAY	2	08:50:00	09:40:00	\N
1148	\N	1B4E	C309	UHU003	P	\N	FRIDAY	5	11:20:00	13:00:00	\N
1116	\N	1B3B	CED CAD	UES101	P	\N	TUESDAY	8	13:50:00	15:30:00	\N
1161	\N	1B4A	D112	UES101	P	SKS	MONDAY	8	13:50:00	15:30:00	\N
1139	1B3	\N	\N	LAB-1	L	MJS	WEDNESDAY	11	16:20:00	17:10:00	\N
1162	\N	1B4B	D102	UES101	P	MND	MONDAY	8	13:50:00	15:30:00	\N
1163	\N	1B4C	D101	UES101	P	PWS	MONDAY	8	13:50:00	15:30:00	\N
1193	\N	1B4D	G325	UPH013	P	\N	WEDNESDAY	8	13:50:00	15:30:00	\N
1194	\N	1B4E	G310	UPH013	P	\N	WEDNESDAY	8	13:50:00	15:30:00	\N
1144	\N	1B4A	F311	UES101	T	\N	FRIDAY	3	09:40:00	10:30:00	\N
1145	\N	1B4D	F312	UES101	T	\N	FRIDAY	3	09:40:00	10:30:00	\N
1146	\N	1B4E	T303	UMA023	T	YK	FRIDAY	3	09:40:00	10:30:00	\N
1147	1B4	\N	\N	SKS	L	\N	FRIDAY	4	10:30:00	11:20:00	\N
1149	\N	1B4E	E312	UPH013	T	\N	FRIDAY	7	13:00:00	13:50:00	\N
1118	\N	1B3A	CED CAD	UES101	P	MNP	TUESDAY	10	15:30:00	17:10:00	First Week
1135	\N	1B3E	B109	UHU003	P	DKS	WEDNESDAY	10	15:30:00	17:10:00	\N
1136	\N	1B3F	B223	UHU003	P	\N	WEDNESDAY	10	15:30:00	17:10:00	\N
1137	\N	1B3G	C309	UHU003	P	\N	WEDNESDAY	10	15:30:00	17:10:00	\N
1155	\N	1B4A	T302	UMA023	T	TA26	MONDAY	5	11:20:00	12:10:00	\N
1156	\N	1B4D	T303	UMA023	T	JAT	MONDAY	5	11:20:00	12:10:00	\N
1157	\N	1B4E	F311	UES101	T	\N	MONDAY	5	11:20:00	12:10:00	\N
1158	\N	1B4A	E311	UPH013	T	\N	MONDAY	6	12:10:00	13:00:00	\N
1159	\N	1B4D	T303	UPH013	T	MKS	MONDAY	6	12:10:00	13:00:00	\N
1160	1B4	\N	\N	NDS	L	\N	MONDAY	6	12:10:00	13:00:00	\N
1138	\N	1B3H	G312	UPH013	P	MJS	WEDNESDAY	10	15:30:00	17:10:00	\N
1119	\N	1B3A	CED CAD	UES101	P	\N	TUESDAY	10	15:30:00	17:10:00	First Week
1172	1B4	\N	\N	RTK	L	\N	THURSDAY	4	10:30:00	11:20:00	\N
1177	\N	1B4B	E312	UMA023	T	TA7	TUESDAY	1	08:00:00	08:50:00	\N
1178	\N	1B4C	E311	UPH013	T	\N	TUESDAY	1	08:00:00	08:50:00	\N
1180	\N	1B4C	T303	UMA023	T	TA6	TUESDAY	2	08:50:00	09:40:00	\N
1181	\N	1B4B	F311	UES101	T	\N	TUESDAY	3	09:40:00	10:30:00	\N
1182	1B4	\N	\N	SKS	L	\N	TUESDAY	4	10:30:00	11:20:00	\N
1189	1B4	\N	\N	LAB-1	L	ALU	TUESDAY	11	16:20:00	17:10:00	\N
1192	\N	1B4C	F311	UES101	T	\N	WEDNESDAY	8	13:50:00	14:40:00	\N
1195	\N	1B4B	T303	UPH013	T	\N	WEDNESDAY	9	14:40:00	15:30:00	\N
1196	1B4	\N	\N	PWS	L	\N	WEDNESDAY	9	14:40:00	15:30:00	\N
1201	\N	1B5A	F311	UES101	T	\N	FRIDAY	1	08:00:00	08:50:00	\N
1153	1B4	\N	LP104	UMA023	L	SYV	MONDAY	3	09:40:00	10:30:00	\N
1154	1B4	\N	LP104	UPH013	L	MKS	MONDAY	4	10:30:00	11:20:00	\N
1164	1B4	\N	LT101	UPH013	L	LKB	MONDAY	12	17:10:00	18:00:00	\N
1165	1B4	\N	LT101	UES101	L	SBH	MONDAY	13	18:00:00	18:50:00	\N
1115	1B3	\N	\N	LAB(CD	L	SBJ	TUESDAY	6	12:10:00	13:00:00	\N
1183	1B4	\N	LP104	UHU003	L	SPK	TUESDAY	7	13:00:00	13:50:00	\N
1184	1B4	\N	LP104	UMA023	L	SYV	TUESDAY	8	13:50:00	14:40:00	\N
1185	1B4	\N	LP104	UES101	L	SKS	TUESDAY	9	14:40:00	15:30:00	\N
1123	1B3	\N	\N	LAB(CD	L	DAS	TUESDAY	11	16:20:00	17:10:00	\N
1124	1B3	\N	LT101	UMA023	L	SSB	TUESDAY	12	17:10:00	18:00:00	\N
1190	1B4	\N	LT101	UMA023	L	SSB	TUESDAY	12	17:10:00	18:00:00	\N
1125	1B3	\N	LT101	UES101	L	SBH	TUESDAY	13	18:00:00	18:50:00	\N
1131	1B3	\N	\N	LAB(CD	L	DAS	WEDNESDAY	4	10:30:00	11:20:00	\N
1132	1B3	\N	LT103	UHU003	L	PA	WEDNESDAY	7	13:00:00	13:50:00	\N
1133	1B3	\N	LT103	UMA023	L	LAW	WEDNESDAY	8	13:50:00	14:40:00	\N
1134	1B3	\N	LT103	UPH013	L	DKS	WEDNESDAY	9	14:40:00	15:30:00	\N
1197	1B4	\N	LP104	UPH013	L	MKS	WEDNESDAY	10	15:30:00	16:20:00	\N
1198	1B4	\N	LP104	UHU003	L	SPK	WEDNESDAY	11	16:20:00	17:10:00	\N
1140	1B3	\N	LT101	UMA023	L	SSB	WEDNESDAY	12	17:10:00	18:00:00	\N
1199	1B4	\N	LT101	UMA023	L	SSB	WEDNESDAY	12	17:10:00	18:00:00	\N
1200	1B4	\N	LT101	UES102	L	SAT	WEDNESDAY	13	18:00:00	18:50:00	\N
1173	1B4	\N	LP104	UES102	L	RTK	THURSDAY	5	11:20:00	12:10:00	\N
1174	1B4	\N	LP104	UES101	L	SKS	THURSDAY	6	12:10:00	13:00:00	\N
1175	1B4	\N	LT101	UPH013	L	LKB	THURSDAY	12	17:10:00	18:00:00	\N
1176	1B4	\N	LT101	UMA023	L	SSB	THURSDAY	13	18:00:00	18:50:00	\N
1142	1B4	\N	LP104	UPH013	L	MKS	FRIDAY	1	08:00:00	08:50:00	\N
1143	1B4	\N	LP104	UMA023	L	SYV	FRIDAY	2	08:50:00	09:40:00	\N
1150	1B4	\N	LT101	UES102	L	SAT	FRIDAY	12	17:10:00	18:00:00	\N
1151	1B4	\N	LT101	UPH013	L	LKB	FRIDAY	13	18:00:00	18:50:00	\N
1202	\N	1B5E	E312	UMA023	T	TA27	FRIDAY	1	08:00:00	08:50:00	\N
1203	1B5	\N	\N	SN	L	\N	FRIDAY	2	08:50:00	09:40:00	\N
240	\N	1C1A	G114	UCB009	P	TA38	TUESDAY	1	08:00:00	09:40:00	\N
1204	\N	1B5E	D112	UES101	P	SNL	FRIDAY	3	09:40:00	11:20:00	\N
1216	\N	1B5A	G325	UPH013	P	\N	MONDAY	3	09:40:00	11:20:00	\N
1220	\N	1B5A	CAD-1	UES101	P	SNL	MONDAY	5	11:20:00	13:00:00	\N
1221	\N	1B5B	D102	UES101	P	ROK	MONDAY	5	11:20:00	13:00:00	\N
1210	\N	1B5A	E312	UPH013	T	\N	MONDAY	1	08:00:00	08:50:00	\N
1211	\N	1B5B	E311	UPH013	T	\N	MONDAY	1	08:00:00	08:50:00	\N
1212	\N	1B5C	T303	UMA023	T	TA14	MONDAY	1	08:00:00	08:50:00	\N
1213	\N	1B5A	E312	UMA023	T	TA22	MONDAY	2	08:50:00	09:40:00	\N
1214	\N	1B5B	T303	UMA023	T	TA14	MONDAY	2	08:50:00	09:40:00	\N
1215	\N	1B5C	T302	UPH013	T	\N	MONDAY	2	08:50:00	09:40:00	\N
1219	1B5	\N	G325	UPH013	L	\N	MONDAY	4	10:30:00	11:20:00	\N
1242	\N	1B5A	SHOP	UES102	P	\N	TUESDAY	5	11:20:00	13:00:00	Second Week
1263	\N	1B6B	G310	UPH013	P	\N	FRIDAY	5	11:20:00	13:00:00	\N
1279	\N	1B6A	D102	UES101	P	ANK	THURSDAY	5	11:20:00	13:00:00	\N
1280	\N	1B6D	B109	UHU003	P	DKS	THURSDAY	5	11:20:00	13:00:00	\N
1281	\N	1B6E	G317	UHU003	P	SAL	THURSDAY	5	11:20:00	13:00:00	\N
1227	\N	1B5D	T302	UPH013	T	\N	THURSDAY	1	08:00:00	08:50:00	\N
1228	\N	1B5D	T303	MA023	T	TA26	THURSDAY	2	08:50:00	09:40:00	\N
1229	\N	1B5E	T302	UPH013	T	\N	THURSDAY	2	08:50:00	09:40:00	\N
1230	\N	1B5B	F312	UES101	T	\N	THURSDAY	3	09:40:00	10:30:00	\N
1232	\N	1B5E	F311	UES101	T	\N	THURSDAY	3	09:40:00	10:30:00	\N
1233	1B5	\N	\N	ROK	L	\N	THURSDAY	4	10:30:00	11:20:00	\N
1256	\N	1B5D	D102	UES101	P	ROK	WEDNESDAY	8	13:50:00	15:30:00	\N
1283	\N	1B6C	G310	UPH013	P	\N	THURSDAY	8	13:50:00	15:30:00	\N
1284	\N	1B6D	D112	UES101	P	PWS	THURSDAY	8	13:50:00	15:30:00	\N
1240	\N	1B5C	F310	UES101	T	\N	TUESDAY	3	09:40:00	10:30:00	\N
1241	1B5	\N	\N	SN	L	\N	TUESDAY	4	10:30:00	11:20:00	\N
1243	1B5	\N	\N	VG	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
1253	1B5	\N	G325	UPH013	L	\N	WEDNESDAY	4	10:30:00	11:20:00	\N
1257	\N	1B5D	F310	UES101	T	\N	WEDNESDAY	10	15:30:00	16:20:00	\N
1262	\N	1B6A	F312	UES101	T	\N	FRIDAY	5	11:20:00	12:10:00	\N
1264	\N	1B6D	F311	UES101	T	\N	FRIDAY	5	11:20:00	12:10:00	\N
1265	1B6	\N	\N	MND	L	\N	FRIDAY	6	12:10:00	13:00:00	\N
1271	\N	1B6E	E312	UMA023	T	TA22	MONDAY	3	09:40:00	10:30:00	\N
1272	\N	1B6E	E306	UPH013	T	\N	MONDAY	4	10:30:00	11:20:00	\N
1278	\N	1B6A	T302	UPH013	T	\N	THURSDAY	4	10:30:00	11:20:00	\N
1282	\N	1B6B	T303	UMA023	T	SNA	THURSDAY	8	13:50:00	14:40:00	\N
1285	\N	1B6E	F311	UES101	T	\N	THURSDAY	8	13:50:00	14:40:00	\N
1286	\N	1B6A	E312	UMA023	T	TA22	THURSDAY	9	14:40:00	15:30:00	\N
1287	\N	1B6B	T302	UPH013	T	\N	THURSDAY	9	14:40:00	15:30:00	\N
1288	1B6	\N	G325	UPH013	L	\N	THURSDAY	9	14:40:00	15:30:00	\N
1222	1B5	\N	LP104	UES101	L	SNL	MONDAY	9	14:40:00	15:30:00	\N
1223	1B5	\N	LP104	UMA023	L	AKP	MONDAY	10	15:30:00	16:20:00	\N
1224	1B5	\N	LP104	UES102	L	VG	MONDAY	11	16:20:00	17:10:00	\N
1274	1B6	\N	LT102	UMA023	L	SYV	MONDAY	11	16:20:00	17:10:00	\N
1225	1B5	\N	LT101	UPH013	L	LKB	MONDAY	12	17:10:00	18:00:00	\N
1275	1B6	\N	LT101	UPH013	L	LKB	MONDAY	12	17:10:00	18:00:00	\N
1226	1B5	\N	LT101	UES101	L	SBH	MONDAY	13	18:00:00	18:50:00	\N
1276	1B6	\N	LT101	UES101	L	SBH	MONDAY	13	18:00:00	18:50:00	\N
1238	1B5	\N	LP104	UPH013	L	RKK	TUESDAY	1	08:00:00	08:50:00	\N
1239	1B5	\N	LP104	UHU003	L	DKS	TUESDAY	2	08:50:00	09:40:00	\N
1244	1B5	\N	LT101	UMA023	L	SSB	TUESDAY	12	17:10:00	18:00:00	\N
1245	1B5	\N	LT101	UES101	L	SBH	TUESDAY	13	18:00:00	18:50:00	\N
1254	1B5	\N	LP104	UMA023	L	AKP	WEDNESDAY	5	11:20:00	12:10:00	\N
1255	1B5	\N	LP104	UPH013	L	RKK	WEDNESDAY	6	12:10:00	13:00:00	\N
1259	1B5	\N	LT101	UES102	L	SAT	WEDNESDAY	13	18:00:00	18:50:00	\N
1277	1B6	\N	LT101	UMA023	L	SYV	THURSDAY	3	09:40:00	10:30:00	\N
1234	1B5	\N	LP105	UES102	L	VG	THURSDAY	5	11:20:00	12:10:00	\N
1235	1B5	\N	LP105	UPH013	L	RKK	THURSDAY	6	12:10:00	13:00:00	\N
1289	1B6	\N	LP104	UPH013	L	SDT	THURSDAY	10	15:30:00	16:20:00	\N
1236	1B5	\N	LT101	UPH013	L	LKB	THURSDAY	12	17:10:00	18:00:00	\N
1237	1B5	\N	LT101	UMA023	L	SSB	THURSDAY	13	18:00:00	18:50:00	\N
1260	1B6	\N	LP104	UHU003	L	SAL	FRIDAY	3	09:40:00	10:30:00	\N
1261	1B6	\N	LP104	UPH013	L	SDT	FRIDAY	4	10:30:00	11:20:00	\N
1205	1B5	\N	LP104	UES101	L	SNL	FRIDAY	7	13:00:00	13:50:00	\N
1206	1B5	\N	LP104	UHU003	L	DKS	FRIDAY	8	13:50:00	14:40:00	\N
1207	1B5	\N	LP104	UMA023	L	AKP	FRIDAY	9	14:40:00	15:30:00	\N
1208	1B5	\N	LT101	UES102	L	SAT	FRIDAY	12	17:10:00	18:00:00	\N
1266	1B6	\N	LT101	UES102	L	SAT	FRIDAY	12	17:10:00	18:00:00	\N
1209	1B5	\N	LT101	UPH013	L	LKB	FRIDAY	13	18:00:00	18:50:00	\N
1267	1B6	\N	LT101	UPH013	L	LKB	FRIDAY	13	18:00:00	18:50:00	\N
241	\N	1C1B	G141	UCB009	P	TA44	TUESDAY	1	08:00:00	09:40:00	\N
1295	\N	1B6B	D112	UES101	P	MND	TUESDAY	3	09:40:00	11:20:00	\N
1296	\N	1B6C	MED	UES101	P	AMT	TUESDAY	3	09:40:00	11:20:00	\N
1294	1B6	\N	\N	AG	L	\N	TUESDAY	2	08:50:00	09:40:00	\N
1297	\N	1B6D	E301	UPH013	T	SDT	TUESDAY	3	09:40:00	10:30:00	\N
1298	\N	1B6D	T303	UMA023	T	TA38	TUESDAY	4	10:30:00	11:20:00	\N
1299	1B6	\N	\N	LAB-2	L	AMT	TUESDAY	4	10:30:00	11:20:00	\N
1320	\N	1B7A	G310	UPH013	P	\N	FRIDAY	3	09:40:00	11:20:00	\N
1323	\N	1B7E	D102	UES101	P	ROK	FRIDAY	3	09:40:00	11:20:00	\N
1332	\N	1B7D	D112	UES101	P	AVS	MONDAY	3	09:40:00	11:20:00	\N
1308	\N	1B6E	D102	UES101	P	NK	WEDNESDAY	5	11:20:00	13:00:00	\N
1345	\N	1B7B	G312	UPH013	P	\N	THURSDAY	5	11:20:00	13:00:00	\N
1346	\N	1B7C	D112	UES101	P	HJS	THURSDAY	5	11:20:00	13:00:00	\N
1309	\N	1B6D	G312	UPH013	P	\N	WEDNESDAY	8	13:50:00	15:30:00	\N
1307	\N	1B6C	T101	UMA023	T	JAT	WEDNESDAY	5	11:20:00	12:10:00	\N
1310	\N	1B6C	E301	UPH013	T	\N	WEDNESDAY	9	14:40:00	15:30:00	\N
1312	\N	1B6B	F312	UES101	T	\N	WEDNESDAY	10	15:30:00	16:20:00	\N
1313	\N	1B6C	F311	UES101	T	\N	WEDNESDAY	10	15:30:00	16:20:00	\N
1315	\N	1B6C	\N	AM	T	\N	WEDNESDAY	11	16:20:00	17:10:00	\N
1316	1B6	\N	\N	LAB-3	L	PPS	WEDNESDAY	11	16:20:00	17:10:00	\N
1328	\N	1B7E	G312	UPH013	P	\N	FRIDAY	8	13:50:00	15:30:00	\N
1375	\N	1B7A	SHOP	UES102	P	\N	WEDNESDAY	8	13:50:00	15:30:00	Second Week
1321	\N	1B7B	E311	UPH013	T	\N	FRIDAY	3	09:40:00	10:30:00	\N
1322	\N	1B7D	T302	UPH013	T	TKR	FRIDAY	3	09:40:00	10:30:00	\N
1324	\N	1B7D	T303	UMA023	T	TA28	FRIDAY	4	10:30:00	11:20:00	\N
1325	1B7	\N	G325	UPH013	L	\N	FRIDAY	4	10:30:00	11:20:00	\N
1311	\N	1B6A	G325	UPH013	P	PPS	WEDNESDAY	10	15:30:00	17:10:00	\N
1314	\N	1B6E	G325	UPH013	P	SDT	WEDNESDAY	10	15:30:00	17:10:00	\N
1329	1B7	\N	G325	UPH013	L	\N	FRIDAY	9	14:40:00	15:30:00	\N
1336	\N	1B7B	D101	UES101	P	HJS	MONDAY	10	15:30:00	17:10:00	\N
1360	\N	1B7A	D101	UES101	P	SCS	TUESDAY	10	15:30:00	17:10:00	\N
1361	\N	1B7B	C309	UHU003	P	\N	TUESDAY	10	15:30:00	17:10:00	\N
1335	\N	1B7E	E203	UMA023	T	VK	MONDAY	9	14:40:00	15:30:00	\N
1337	\N	1B7E	E306	UPH013	T	\N	MONDAY	10	15:30:00	16:20:00	\N
1344	\N	1B7A	F311	UES101	T	\N	THURSDAY	5	11:20:00	12:10:00	\N
1347	\N	1B7E	F312	UES101	T	\N	THURSDAY	5	11:20:00	12:10:00	\N
1348	1B7	\N	\N	SCS	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
1354	\N	1B7A	E306	UPH013	T	\N	TUESDAY	3	09:40:00	10:30:00	\N
1355	\N	1B7C	E312	UMA023	T	TA28	TUESDAY	3	09:40:00	10:30:00	\N
1356	\N	1B7A	E312	UMA023	T	JAT	TUESDAY	4	10:30:00	11:20:00	\N
1357	\N	1B7C	E306	UPH013	T	\N	TUESDAY	4	10:30:00	11:20:00	\N
1362	1B7	\N	\N	LAB-3	L	SCS	TUESDAY	11	16:20:00	17:10:00	\N
1365	\N	1B7C	F312	UES101	T	\N	WEDNESDAY	1	08:00:00	08:50:00	\N
1366	\N	1B7D	F310	UES101	T	\N	WEDNESDAY	1	08:00:00	08:50:00	\N
1367	\N	1B7B	T303	UMA023	T	TA29	WEDNESDAY	2	08:50:00	09:40:00	\N
1368	1B7	\N	\N	RBD	L	\N	WEDNESDAY	2	08:50:00	09:40:00	\N
1369	\N	1B7B	F310	UES101	T	\N	WEDNESDAY	3	09:40:00	10:30:00	\N
1372	1B7	\N	\N	SCS	L	\N	WEDNESDAY	4	10:30:00	11:20:00	\N
1376	1B7	\N	\N	VS	L	\N	WEDNESDAY	9	14:40:00	15:30:00	\N
1334	1B7	\N	LP104	UHU003	L	NSD	MONDAY	8	13:50:00	14:40:00	\N
1339	1B7	\N	LT101	UES101	L	SBH	MONDAY	13	18:00:00	18:50:00	\N
1358	1B7	\N	LP104	UMA023	L	JAT	TUESDAY	5	11:20:00	12:10:00	\N
1359	1B7	\N	LP104	UPH013	L	LKB	TUESDAY	6	12:10:00	13:00:00	\N
1300	1B6	\N	LP105	UHU003	L	SAL	TUESDAY	8	13:50:00	14:40:00	\N
1301	1B6	\N	LP105	UES101	L	NK	TUESDAY	9	14:40:00	15:30:00	\N
1302	1B6	\N	LT101	UMA023	L	SYV	TUESDAY	10	15:30:00	16:20:00	\N
1303	1B6	\N	LT101	UMA023	L	SSB	TUESDAY	12	17:10:00	18:00:00	\N
1363	1B7	\N	LT101	UMA023	L	SSB	TUESDAY	12	17:10:00	18:00:00	\N
1304	1B6	\N	LT101	UES101	L	SBH	TUESDAY	13	18:00:00	18:50:00	\N
1364	1B7	\N	LT101	UES101	L	SBH	TUESDAY	13	18:00:00	18:50:00	\N
1305	1B6	\N	LP104	UES102	L	VS	WEDNESDAY	3	09:40:00	10:30:00	\N
1306	1B6	\N	LP104	UES101	L	NK	WEDNESDAY	4	10:30:00	11:20:00	\N
1373	1B7	\N	LP105	UPH013	L	LKB	WEDNESDAY	5	11:20:00	12:10:00	\N
1374	1B7	\N	LP105	UES102	L	PKC	WEDNESDAY	6	12:10:00	13:00:00	\N
1317	1B6	\N	LT101	UMA023	L	SSB	WEDNESDAY	12	17:10:00	18:00:00	\N
1318	1B6	\N	LT101	UES102	L	SAT	WEDNESDAY	13	18:00:00	18:50:00	\N
1378	1B7	\N	LT101	UES102	L	SAT	WEDNESDAY	13	18:00:00	18:50:00	\N
1340	1B7	\N	LP104	UES101	L	SCS	THURSDAY	1	08:00:00	08:50:00	\N
1341	1B7	\N	LP104	UPH013	L	LKB	THURSDAY	2	08:50:00	09:40:00	\N
1342	1B7	\N	LP104	UHU003	L	NSD	THURSDAY	3	09:40:00	10:30:00	\N
1343	1B7	\N	LP104	UMA023	L	JAT	THURSDAY	4	10:30:00	11:20:00	\N
1290	1B6	\N	LP104	UES102	L	VS	THURSDAY	11	16:20:00	17:10:00	\N
1291	1B6	\N	LT101	UPH013	L	LKB	THURSDAY	12	17:10:00	18:00:00	\N
1349	1B7	\N	LT101	UPH013	L	LKB	THURSDAY	12	17:10:00	18:00:00	\N
1292	1B6	\N	LT101	UMA023	L	SSB	THURSDAY	13	18:00:00	18:50:00	\N
1350	1B7	\N	LT101	UMA023	L	SSB	THURSDAY	13	18:00:00	18:50:00	\N
1326	1B7	\N	LP104	UES102	L	PKC	FRIDAY	5	11:20:00	12:10:00	\N
1327	1B7	\N	LP104	UMA023	L	JAT	FRIDAY	6	12:10:00	13:00:00	\N
1330	1B7	\N	LT101	UES102	L	SAT	FRIDAY	12	17:10:00	18:00:00	\N
1331	1B7	\N	LT101	UPH013	L	LKB	FRIDAY	13	18:00:00	18:50:00	\N
1379	\N	1B8A	F310	UES101	T	\N	FRIDAY	1	08:00:00	08:50:00	\N
1380	1B8	\N	\N	VVK/AP	L	\N	FRIDAY	2	08:50:00	09:40:00	\N
242	\N	1C1C	G253A	UCB009	P	TA9	TUESDAY	1	08:00:00	09:40:00	\N
1406	\N	1B8E	G310	UPH013	P	\N	THURSDAY	3	09:40:00	11:20:00	\N
1384	1B8	\N	\N	LAB-1	L	AMR	FRIDAY	11	16:20:00	17:10:00	\N
1419	\N	1B8A	D119	UES101	P	\N	TUESDAY	3	09:40:00	11:20:00	Second Week
1387	1B8	\N	LP105	UES102	L	\N	MONDAY	2	08:50:00	09:40:00	\N
1454	\N	1B9A	B109	UHU003	P	\N	MONDAY	3	09:40:00	11:20:00	\N
1455	\N	1B9B	D119	UES101	P	\N	MONDAY	3	09:40:00	11:20:00	\N
1391	\N	1B8A	\N	SA	T	\N	MONDAY	9	14:40:00	15:30:00	\N
1397	1B8	\N	\N	LAB-2	L	DPS	MONDAY	11	16:20:00	17:10:00	\N
1410	\N	1B8C	D119	UES101	P	\N	THURSDAY	5	11:20:00	13:00:00	\N
1448	\N	1B9E	D119	UES101	P	\N	FRIDAY	7	13:00:00	14:40:00	\N
1401	\N	1B8E	T303	UPH013	T	\N	THURSDAY	1	08:00:00	08:50:00	\N
1402	\N	1B8E	E312	UMA023	T	TA30	THURSDAY	2	08:50:00	09:40:00	\N
1403	\N	1B8B	F310	UES101	T	\N	THURSDAY	3	09:40:00	10:30:00	\N
1404	\N	1B8C	T302	UPH013	T	\N	THURSDAY	3	09:40:00	10:30:00	\N
1405	\N	1B8D	T303	UMA023	T	SNA	THURSDAY	3	09:40:00	10:30:00	\N
1407	\N	1B8C	T303	UMA023	T	SNA	THURSDAY	4	10:30:00	11:20:00	\N
1408	\N	1B8D	E306	UPH013	T	PPS	THURSDAY	4	10:30:00	11:20:00	\N
1409	1B8	\N	\N	SBJ	L	\N	THURSDAY	4	10:30:00	11:20:00	\N
1390	\N	1B8A	SHOP	UES102	P	\N	MONDAY	8	13:50:00	15:30:00	Second Week
1423	\N	1B8C	G312	UPH013	P	\N	TUESDAY	8	13:50:00	15:30:00	\N
1416	\N	1B8D	F310	UES101	T	\N	TUESDAY	1	08:00:00	08:50:00	\N
1417	1B8	\N	\N	APC-5	L	\N	TUESDAY	2	08:50:00	09:40:00	\N
1420	\N	1B8E	F313	UES101	T	\N	TUESDAY	3	09:40:00	10:30:00	\N
1421	1B8	\N	\N	AMR	L	\N	TUESDAY	4	10:30:00	11:20:00	\N
1422	\N	1B8A	T303	UMA023	T	TA29	TUESDAY	8	13:50:00	14:40:00	\N
1425	\N	1B8A	E306	UPH013	T	\N	TUESDAY	9	14:40:00	15:30:00	\N
1426	1B8	\N	G325	UPH013	L	\N	TUESDAY	9	14:40:00	15:30:00	\N
1424	\N	1B8D	G310	UPH013	P	\N	TUESDAY	8	13:50:00	15:30:00	\N
1411	\N	1B8A	B223	UHU003	P	EF	THURSDAY	9	14:40:00	16:20:00	\N
1412	\N	1B8B	G317	UHU003	P	\N	THURSDAY	9	14:40:00	16:20:00	\N
1383	\N	1B8E	D119	UES101	P	AMR	FRIDAY	10	15:30:00	17:10:00	\N
1431	1B8	\N	LP105	UES102	L	\N	WEDNESDAY	1	08:00:00	08:50:00	\N
1392	\N	1B8A	G310	UPH013	P	DPS	MONDAY	10	15:30:00	17:10:00	\N
1433	\N	1B8B	E312	UPH013	T	\N	WEDNESDAY	4	10:30:00	11:20:00	\N
1393	\N	1B8B	G325	UPH013	P	\N	MONDAY	10	15:30:00	17:10:00	\N
1394	\N	1B8C	B109	UHU003	P	\N	MONDAY	10	15:30:00	17:10:00	\N
1395	\N	1B8D	G317	UHU003	P	SHS	MONDAY	10	15:30:00	17:10:00	\N
1437	\N	1B8B	T303	UMA023	T	SNA	WEDNESDAY	10	15:30:00	16:20:00	\N
1438	\N	1B8C	F313	UES101	T	\N	WEDNESDAY	10	15:30:00	16:20:00	\N
1439	1B8	\N	\N	APC-1	L	\N	WEDNESDAY	11	16:20:00	17:10:00	\N
1418	\N	1B8A	CED CAD(CD 119)	UES101	P	VVK	TUESDAY	3	09:40:00	11:20:00	First Week
1442	\N	1B9B	F310	UES101	T	\N	FRIDAY	1	08:00:00	08:50:00	\N
1443	\N	1B9C	E306	UPH013	T	\N	FRIDAY	2	08:50:00	09:40:00	\N
1444	1B9	\N	\N	RSF1	L	\N	FRIDAY	2	08:50:00	09:40:00	\N
1445	\N	1B9C	E312	UMA023	T	TA31	FRIDAY	5	11:20:00	12:10:00	\N
1446	\N	1B9D	T303	UMA023	T	SNA	FRIDAY	5	11:20:00	12:10:00	\N
1447	\N	1B9D	T303	UPH013	T	\N	FRIDAY	6	12:10:00	13:00:00	\N
1456	\N	1B9E	E313	UMA023	T	TA33	MONDAY	3	09:40:00	10:30:00	\N
1457	\N	1B9E	E312	UPH013	T	\N	MONDAY	4	10:30:00	11:20:00	\N
1460	\N	1B9A	F310	UES101	T	\N	MONDAY	10	15:30:00	16:20:00	\N
1461	\N	1B9E	F312	UES101	T	\N	MONDAY	10	15:30:00	16:20:00	\N
1462	1B9	\N	\N	PTK/AP	L	\N	MONDAY	11	16:20:00	17:10:00	\N
1467	1B9	\N	G325	UPH013	L	\N	THURSDAY	2	08:50:00	09:40:00	\N
1389	1B8	\N	LP105	UPH013	L	TKR	MONDAY	4	10:30:00	11:20:00	\N
1458	1B9	\N	LP105	UMA023	L	SNA	MONDAY	5	11:20:00	12:10:00	\N
1459	1B9	\N	LP105	UES101	L	PTK	MONDAY	6	12:10:00	13:00:00	\N
1463	1B9	\N	LT101	UPH013	L	LKB	MONDAY	12	17:10:00	18:00:00	\N
1399	1B8	\N	LT101	UES101	L	SBH	MONDAY	13	18:00:00	18:50:00	\N
1464	1B9	\N	LT101	UES101	L	SBH	MONDAY	13	18:00:00	18:50:00	\N
1427	1B8	\N	LP105	UPH013	L	TKR	TUESDAY	10	15:30:00	16:20:00	\N
1428	1B8	\N	LP105	UHU003	L	EF	TUESDAY	11	16:20:00	17:10:00	\N
1429	1B8	\N	LT101	UMA023	L	SSB	TUESDAY	12	17:10:00	18:00:00	\N
1430	1B8	\N	LT101	UES101	L	SBH	TUESDAY	13	18:00:00	18:50:00	\N
1432	1B8	\N	LP105	UPH013	L	TKR	WEDNESDAY	2	08:50:00	09:40:00	\N
1434	1B8	\N	LP105	UES101	L	VVK	WEDNESDAY	7	13:00:00	13:50:00	\N
1435	1B8	\N	LP105	UMA023	L	SKS	WEDNESDAY	8	13:50:00	14:40:00	\N
1436	1B8	\N	LP105	UHU003	L	EF	WEDNESDAY	9	14:40:00	15:30:00	\N
1440	1B8	\N	LT101	UMA023	L	SSB	WEDNESDAY	12	17:10:00	18:00:00	\N
1413	1B8	\N	LT101	UPH013	L	LKB	THURSDAY	12	17:10:00	18:00:00	\N
1414	1B8	\N	LT101	UMA023	L	SSB	THURSDAY	13	18:00:00	18:50:00	\N
1381	1B8	\N	LP105	UMA023	L	SKS	FRIDAY	7	13:00:00	13:50:00	\N
1382	1B8	\N	LP105	UES101	L	VVK	FRIDAY	8	13:50:00	14:40:00	\N
1449	1B9	\N	LP105	UMA023	L	SNA	FRIDAY	9	14:40:00	15:30:00	\N
1450	1B9	\N	LP105	UPH013	L	SDV	FRIDAY	10	15:30:00	16:20:00	\N
1385	1B8	\N	LT101	UES102	L	SAT	FRIDAY	12	17:10:00	18:00:00	\N
1451	1B9	\N	LT101	UES102	L	SAT	FRIDAY	12	17:10:00	18:00:00	\N
1386	1B8	\N	LT101	UPH013	L	LKB	FRIDAY	13	18:00:00	18:50:00	\N
1452	1B9	\N	LT101	UPH013	L	LKB	FRIDAY	13	18:00:00	18:50:00	\N
1472	1B9	\N	G325	UPH013	L	\N	THURSDAY	4	10:30:00	11:20:00	\N
1476	1B9	\N	G325	UPH013	L	\N	THURSDAY	9	14:40:00	15:30:00	\N
1170	\N	1B4E	D112	UES101	P	NDS	THURSDAY	1	08:00:00	09:40:00	\N
1469	\N	1B9A	D119	UES101	P	\N	THURSDAY	3	09:40:00	11:20:00	Second Week
1470	\N	1B9C	G325	UPH013	P	\N	THURSDAY	3	09:40:00	11:20:00	\N
1471	\N	1B9D	C309	UHU003	P	\N	THURSDAY	3	09:40:00	11:20:00	\N
1526	\N	2X1B	C212	UTA016	P	DG	THURSDAY	8	13:50:00	15:30:00	Second Week
1506	\N	2X1A	L307	UAI302	P	SAK	FRIDAY	3	09:40:00	11:20:00	\N
1525	\N	2X1A	G309	UMA021	P	TA27	THURSDAY	5	11:20:00	13:00:00	\N
1485	\N	1B9A	E312	UMA023	T	TA30	TUESDAY	8	13:50:00	14:40:00	\N
1486	\N	1B9A	E301	UPH013	T	\N	TUESDAY	9	14:40:00	15:30:00	\N
1489	\N	1B9D	F310	UES101	T	\N	TUESDAY	10	15:30:00	16:20:00	\N
1491	1B9	\N	\N	RSF2	L	\N	TUESDAY	11	16:20:00	17:10:00	\N
1473	\N	1B9A	G312	UPH013	P	\N	THURSDAY	8	13:50:00	15:30:00	\N
1474	\N	1B9B	G325	UPH013	P	\N	THURSDAY	8	13:50:00	15:30:00	\N
1495	1B9	\N	\N	APS	L	\N	WEDNESDAY	4	10:30:00	11:20:00	\N
1496	\N	1B9B	E312	UMA023	T	TA31	WEDNESDAY	8	13:50:00	14:40:00	\N
1497	\N	1B9C	F310	UES101	T	\N	WEDNESDAY	8	13:50:00	14:40:00	\N
1498	\N	1B9B	E306	UPH013	T	\N	WEDNESDAY	9	14:40:00	15:30:00	\N
1499	1B9	\N	\N	APC2	L	\N	WEDNESDAY	9	14:40:00	15:30:00	\N
1475	\N	1B9C	D119	UES101	P	\N	THURSDAY	8	13:50:00	15:30:00	\N
1513	\N	2X1D	L005	UCS301	P	HYT-RA	FRIDAY	8	13:50:00	15:30:00	\N
1527	\N	2X1B	F315	UTA016	P	DG	THURSDAY	8	13:50:00	15:30:00	Second Week
1528	\N	2X1C	G309	UMA021	P	AJD	THURSDAY	8	13:50:00	15:30:00	\N
1533	\N	2X1A	L209	UAI301	P	ASK	TUESDAY	8	13:50:00	15:30:00	\N
1534	\N	2X1B	L004	UCS301	P	JOT	TUESDAY	8	13:50:00	15:30:00	\N
1553	\N	2X2B	F315(C212)	UTA016	P	VKS	FRIDAY	10	15:30:00	17:10:00	First Week
1536	\N	2X1C	F314	UTA016	P	\N	TUESDAY	8	13:50:00	15:30:00	Second Week
1487	\N	1B9B	B109	UHU003	P	\N	TUESDAY	10	15:30:00	17:10:00	\N
1488	\N	1B9C	G317	UHU003	P	SAL	TUESDAY	10	15:30:00	17:10:00	\N
1490	\N	1B9E	B223	UHU003	P	\N	TUESDAY	10	15:30:00	17:10:00	\N
1520	\N	2X1D	L201	UCS303	P	ASN	MONDAY	10	15:30:00	17:10:00	\N
1529	\N	2X1B	L307	UAI302	P	SAK	THURSDAY	10	15:30:00	17:10:00	\N
1530	\N	2X1D	L307	UAI302	P	SAK	THURSDAY	10	15:30:00	17:10:00	\N
1539	\N	2X1B	G201	UMA021	P	TA28	TUESDAY	10	15:30:00	17:10:00	\N
1540	\N	2X1C	L201	UCS303	P	SHD	TUESDAY	10	15:30:00	17:10:00	\N
1482	1B9	\N	LP105	UES102	L	APS	TUESDAY	2	08:50:00	09:40:00	\N
1483	1B9	\N	LP105	UPH013	L	SDV	TUESDAY	3	09:40:00	10:30:00	\N
1484	1B9	\N	LP105	UMA023	L	SNA	TUESDAY	4	10:30:00	11:20:00	\N
1492	1B9	\N	LT101	UMA023	L	SSB	TUESDAY	12	17:10:00	18:00:00	\N
1500	1B9	\N	LP105	UES102	L	APS	WEDNESDAY	10	15:30:00	16:20:00	\N
1501	1B9	\N	LP105	UPH013	L	SDV	WEDNESDAY	11	16:20:00	17:10:00	\N
1502	1B9	\N	LT101	UMA023	L	SSB	WEDNESDAY	12	17:10:00	18:00:00	\N
1503	1B9	\N	LT101	UES102	L	SAT	WEDNESDAY	13	18:00:00	18:50:00	\N
1477	1B9	\N	LP105	UHU003	L	KBJ	THURSDAY	10	15:30:00	16:20:00	\N
1478	1B9	\N	LP105	UES101	L	PTK	THURSDAY	11	16:20:00	17:10:00	\N
1479	1B9	\N	LT101	UPH013	L	LKB	THURSDAY	12	17:10:00	18:00:00	\N
1480	1B9	\N	LT101	UMA023	L	SSB	THURSDAY	13	18:00:00	18:50:00	\N
1517	2X1	\N	LT303	UCS301	L	SIK	MONDAY	7	13:00:00	13:50:00	\N
1518	2X1	\N	LT303	UCS303	L	SHD	MONDAY	8	13:50:00	14:40:00	\N
1519	2X1	\N	LT303	UMA021	L	MH	MONDAY	9	14:40:00	15:30:00	\N
1543	2X1	\N	LT302	UAI301	L	ASK	WEDNESDAY	7	13:00:00	13:50:00	\N
1545	2X1	\N	LT302	UCS301	L	SIK	WEDNESDAY	9	14:40:00	15:30:00	\N
1546	2X1	\N	LT101	UTA016	L	DG	WEDNESDAY	11	16:20:00	17:10:00	\N
1521	2X1	\N	LT402	UMA021	L	MH	THURSDAY	1	08:00:00	08:50:00	\N
1522	2X1	\N	LT402	UAI301	L	ASK	THURSDAY	2	08:50:00	09:40:00	\N
1531	2X1	\N	\N	ALTERN	L	SAK	THURSDAY	11	16:20:00	17:10:00	\N
1504	2X1	\N	LT301	UCS303	L	SHD	FRIDAY	1	08:00:00	08:50:00	\N
1505	2X1	\N	LT301	UCS303	L	ASK	FRIDAY	2	08:50:00	09:40:00	\N
1510	2X1	\N	\N	ALTERN	L	TA33	FRIDAY	4	10:30:00	11:20:00	\N
1511	2X1	\N	LT403	UMA021	L	MH	FRIDAY	5	11:20:00	12:10:00	\N
1512	2X1	\N	LT403	UCS301	L	SIK	FRIDAY	6	12:10:00	13:00:00	\N
1550	2X2	\N	LT402	UCS303	L	VBJ	FRIDAY	7	13:00:00	13:50:00	\N
1551	2X2	\N	LT402	UCS301	L	JOT	FRIDAY	8	13:50:00	14:40:00	\N
1541	\N	2X1D	L209	UAI301	P	VBH	TUESDAY	10	15:30:00	17:10:00	\N
1552	\N	2X2A	G307	UMA021	P	RA6	FRIDAY	10	15:30:00	17:10:00	\N
1494	\N	1B9A	SHOP	UES102	P	\N	WEDNESDAY	3	09:40:00	11:20:00	Second Week
1468	\N	1B9A	CED CAD(CD 119)	UES101	P	PTK	THURSDAY	3	09:40:00	11:20:00	First Week
1535	\N	2X1C	F314	UTA016	P	DKS	TUESDAY	8	13:50:00	15:30:00	First Week
1537	\N	2X1D	F315	UTA016	P	ASL	TUESDAY	8	13:50:00	15:30:00	First Week
1570	\N	2X2B	L206	UCS303	P	MDP-RA	THURSDAY	3	09:40:00	11:20:00	\N
1575	\N	2X2A	L307	UAI302	P	SAK	TUESDAY	3	09:40:00	11:20:00	\N
1576	\N	2X2B	L307	UAI302	P	SAK	TUESDAY	3	09:40:00	11:20:00	\N
1596	\N	2J1A	B301	UCS321	P	\N	FRIDAY	3	09:40:00	11:20:00	\N
1608	\N	2J1A	BIO PROCESS	UBM003	P	\N	THURSDAY	3	09:40:00	11:20:00	\N
1558	\N	2X2A	L206	UCS303	P	MDP-RA	MONDAY	5	11:20:00	13:00:00	\N
1559	\N	2X2B	G204	UMA021	P	TA28	MONDAY	5	11:20:00	13:00:00	\N
1560	\N	2X2C	L003	UCS301	P	ANK-RA	MONDAY	5	11:20:00	13:00:00	\N
1594	2J1	\N	E307	UBM003	L	\N	FRIDAY	1	08:00:00	08:50:00	\N
1597	2J1	\N	\N	KKG	L	\N	FRIDAY	4	10:30:00	11:20:00	\N
1605	2J1	\N	\N	KKG	L	\N	MONDAY	9	14:40:00	15:30:00	\N
1607	2J1	\N	E307	UBM003	L	\N	MONDAY	11	16:20:00	17:10:00	\N
1612	\N	2J1A	E307	UBM009	T	DBD	THURSDAY	10	15:30:00	16:20:00	\N
1567	2X2	\N	LT102	UTA016	L	\N	MONDAY	12	17:10:00	18:00:00	Second Week
1617	\N	2J1A	E307	UBM031	T	TA6	TUESDAY	10	15:30:00	16:20:00	\N
1622	\N	2J1A	E307	UBM009	T	DBD	WEDNESDAY	9	14:40:00	15:30:00	\N
1623	2J1	\N	E307	UBM003	L	\N	WEDNESDAY	10	15:30:00	16:20:00	\N
1562	\N	2X2D	F314	UTA016	P	\N	MONDAY	5	11:20:00	13:00:00	Second Week
1563	\N	2X2E	L003	UCS301	P	KAPIL TOMA	MONDAY	5	11:20:00	13:00:00	\N
1571	\N	2X2D	L005	UCS301	P	KAP	THURSDAY	5	11:20:00	13:00:00	\N
1628	\N	2G1A	B303	UCH301	T	HH	FRIDAY	5	11:20:00	12:10:00	\N
1564	\N	2X2A	L003	UCS301	P	YSH-RA	MONDAY	8	13:50:00	15:30:00	\N
1565	\N	2X2B	L209	UAI301	P	VBH	MONDAY	8	13:50:00	15:30:00	\N
1572	\N	2X2C	G204	UMA021	P	RA1	THURSDAY	8	13:50:00	15:30:00	\N
1573	\N	2X2E	L107	UCS303	P	\N	THURSDAY	8	13:50:00	15:30:00	\N
1633	2G1	\N	LT101	UTD003	L	\N	MONDAY	10	15:30:00	16:20:00	\N
1634	2G1	\N	\N	SSS	L	\N	MONDAY	11	16:20:00	17:10:00	\N
1604	\N	2J1A	B301	UCS321	P	\N	MONDAY	8	13:50:00	15:30:00	\N
1639	\N	2G1A	MOL BIO	UBT311	P	MKB	THURSDAY	9	14:40:00	16:20:00	\N
1637	\N	2G1C	B303	UCH301	T	HH	THURSDAY	5	11:20:00	12:10:00	\N
1554	\N	2X2B	F315	UTA016	P	\N	FRIDAY	10	15:30:00	17:10:00	Second Week
1601	2J1	\N	E307	UBM031	L	SUM	MONDAY	3	09:40:00	10:30:00	\N
1630	2G1	\N	B303	UBT309	L	MKB	MONDAY	4	10:30:00	11:20:00	\N
1602	2J1	\N	E307	UMA017	L	AKP	MONDAY	4	10:30:00	11:20:00	\N
1631	2G1	\N	B303	UBT307	L	DS	MONDAY	5	11:20:00	12:10:00	\N
1603	2J1	\N	E307	UBM017	L	DBM	MONDAY	5	11:20:00	12:10:00	\N
1632	2G1	\N	B303	UCH301	L	HH	MONDAY	6	12:10:00	13:00:00	\N
1606	2J1	\N	E307	UBM009	L	DBD	MONDAY	10	15:30:00	16:20:00	\N
1615	2J1	\N	E307	UBM031	L	SUM	TUESDAY	8	13:50:00	14:40:00	\N
1618	2J1	\N	E307	UMA017	L	AKP	TUESDAY	11	16:20:00	17:10:00	\N
1621	2J1	\N	E307	UBM024	L	SGK	WEDNESDAY	8	13:50:00	14:40:00	\N
1624	2J1	\N	E307	UMA017	L	AKP	WEDNESDAY	11	16:20:00	17:10:00	\N
1635	2G1	\N	B303	UBT308	L	OVQ	THURSDAY	3	09:40:00	10:30:00	\N
1636	2G1	\N	B303	UBT309	L	MKB	THURSDAY	4	10:30:00	11:20:00	\N
1638	2G1	\N	B307	UBT307	L	DS	THURSDAY	6	12:10:00	13:00:00	\N
1610	2J1	\N	E307	UBM008	L	DBM	THURSDAY	8	13:50:00	14:40:00	\N
1611	2J1	\N	E307	UBM009	L	DBD	THURSDAY	9	14:40:00	15:30:00	\N
1613	2J1	\N	E307	UMA017	L	AKP	THURSDAY	11	16:20:00	17:10:00	\N
1625	2G1	\N	B303	UCH301	L	HH	FRIDAY	2	08:50:00	09:40:00	\N
1595	2J1	\N	E307	UBM008	L	DBM	FRIDAY	2	08:50:00	09:40:00	\N
1626	2G1	\N	B303	UBT310	L	SS	FRIDAY	3	09:40:00	10:30:00	\N
1627	2G1	\N	B303	UBT308	L	OVQ	FRIDAY	4	10:30:00	11:20:00	\N
1598	2J1	\N	E307	UMA017	L	AKP	FRIDAY	5	11:20:00	12:10:00	\N
1599	2J1	\N	E307	UBM031	L	SUM	FRIDAY	6	12:10:00	13:00:00	\N
1557	2X2	\N	LT401	UAI301	L	HAR	MONDAY	3	09:40:00	10:30:00	\N
1566	2X2	\N	LT303	UMA021	L	PRO	MONDAY	10	15:30:00	16:20:00	\N
1577	2X2	\N	\N	ALTERN	L	SAK	TUESDAY	4	10:30:00	11:20:00	\N
1578	2X2	\N	LT303	UCS303	L	VBJ	TUESDAY	5	11:20:00	12:10:00	\N
1579	2X2	\N	LT303	UMA021	L	PRO	TUESDAY	6	12:10:00	13:00:00	\N
1580	2X2	\N	T105	UAI301	L	RAH	TUESDAY	8	13:50:00	14:40:00	\N
1584	2X2	\N	\N	ALTERN	L	SAK	WEDNESDAY	2	08:50:00	09:40:00	\N
1586	2X2	\N	LT303	UCS301	L	JOT	WEDNESDAY	8	13:50:00	14:40:00	\N
1587	2X2	\N	LT303	UCS303	L	VBJ	WEDNESDAY	9	14:40:00	15:30:00	\N
1568	2X2	\N	LT303	UMA021	L	PRO	THURSDAY	1	08:00:00	08:50:00	\N
1569	2X2	\N	LT303	UCS301	L	JOT	THURSDAY	2	08:50:00	09:40:00	\N
1555	\N	2X2C	L011	UAI301	P	VBH	FRIDAY	10	15:30:00	17:10:00	\N
1556	\N	2X2D	L209	UAI301	P	VRN-CRA	FRIDAY	10	15:30:00	17:10:00	\N
1574	\N	2X2A	L209	UAI301	P	VBH	THURSDAY	10	15:30:00	17:10:00	\N
1589	\N	2X2A	F314	UTA016	P	\N	WEDNESDAY	10	15:30:00	17:10:00	Second Week
1590	\N	2X2B	L003	UCS301	P	DKA-RA	WEDNESDAY	10	15:30:00	17:10:00	\N
252	\N	1C1A	H221	UES013	P	SVG	WEDNESDAY	1	08:00:00	09:40:00	First Week
1561	\N	2X2D	F314	UTA016	P	SPS	MONDAY	5	11:20:00	13:00:00	First Week
1588	\N	2X2A	F314	UTA016	P	VG	WEDNESDAY	10	15:30:00	17:10:00	First Week
1643	2G1	\N	B303	UBT321	L	\N	TUESDAY	4	10:30:00	11:20:00	\N
1644	2G1	\N	\N	AKU	L	\N	TUESDAY	5	11:20:00	12:10:00	\N
253	\N	1C1A	H221	UES013	P	\N	WEDNESDAY	1	08:00:00	09:40:00	Second Week
1657	\N	2U1A	C218	UCE306	P	HSC	MONDAY	3	09:40:00	11:20:00	\N
1725	\N	2B1A	D122	UCE308	P	NEN	MONDAY	3	09:40:00	11:20:00	\N
1722	\N	2B1B	C218	UCE306	P	HSC	FRIDAY	5	11:20:00	13:00:00	\N
1723	\N	2B1C	D122	UCE308	P	NEN	FRIDAY	5	11:20:00	13:00:00	\N
1650	\N	2G1D	B307	UCH301	T	HH	WEDNESDAY	6	12:10:00	13:00:00	\N
1651	\N	2G1B	B303	UCH301	T	HH	WEDNESDAY	9	14:40:00	15:30:00	\N
1653	2G1	\N	\N	AKU	L	\N	WEDNESDAY	11	16:20:00	17:10:00	\N
1654	2U1	\N	F104	UCS321	L	\N	FRIDAY	3	09:40:00	10:30:00	\N
1655	2U1	\N	\N	ABK	L	\N	FRIDAY	4	10:30:00	11:20:00	\N
1656	2U1	\N	H108	UCC306	L	\N	FRIDAY	5	11:20:00	12:10:00	\N
1658	2U1	\N	\N	LAB-2	L	HSC	MONDAY	4	10:30:00	11:20:00	\N
1661	\N	2U1A	E303	UCC306	T	TPK	MONDAY	9	14:40:00	15:30:00	\N
1663	2U1	\N	\N	SSS	L	\N	MONDAY	11	16:20:00	17:10:00	\N
1669	2U1	\N	\N	ABK	L	\N	THURSDAY	10	15:30:00	16:20:00	\N
1670	2U1	\N	F104	UCE306	L	\N	TUESDAY	3	09:40:00	10:30:00	\N
1674	2U1	\N	W123	UCC305	L	\N	TUESDAY	9	14:40:00	15:30:00	\N
1675	2U1	\N	\N	LAB(W1	L	SHR	TUESDAY	10	15:30:00	16:20:00	\N
1677	2U1	\N	F104	UCE306	L	\N	WEDNESDAY	3	09:40:00	10:30:00	\N
1640	\N	2G1B	MICRO	UBT311	P	MG	THURSDAY	9	14:40:00	16:20:00	\N
1681	\N	2U1A	LP109	UCC305	T	SHR	WEDNESDAY	9	14:40:00	15:30:00	\N
1641	\N	2G1C	BIOPROCESS	UBT311	P	OVQ	THURSDAY	9	14:40:00	16:20:00	\N
1652	\N	2G1A	B303	UBT321	P	\N	WEDNESDAY	10	15:30:00	17:10:00	\N
1662	\N	2U1A	LT101	UTD003	P	\N	MONDAY	10	15:30:00	17:10:00	\N
1682	\N	2U1A	D122	UCC302	P	SCH	WEDNESDAY	10	15:30:00	17:10:00	\N
1688	\N	2A1A	E303	UCH302	T	JPK	MONDAY	3	09:40:00	10:30:00	\N
1689	\N	2A1B	E302	UCH307	T	HPB	MONDAY	3	09:40:00	10:30:00	\N
1703	\N	2A1A	G249	UES012	P	BCM	THURSDAY	10	15:30:00	17:10:00	\N
1691	2A1	\N	LT101	UTD003	L	\N	MONDAY	5	11:20:00	12:10:00	\N
1692	2A1	\N	\N	SSS	L	\N	MONDAY	6	12:10:00	13:00:00	\N
1695	\N	2A1B	E303	UCH302	T	JPK	MONDAY	11	16:20:00	17:10:00	\N
1704	\N	2A1B	G321	UES012	P	BNC	THURSDAY	10	15:30:00	17:10:00	\N
1719	\N	2A1A	E302	UCS321	P	\N	WEDNESDAY	11	16:20:00	18:00:00	\N
1700	\N	2A1A	E303	UCH307	T	HPB	THURSDAY	6	12:10:00	13:00:00	\N
1701	\N	2A1B	E302	UES012	T	BCM	THURSDAY	6	12:10:00	13:00:00	\N
1702	\N	2A1B	E303	UCH301	T	RKG	THURSDAY	9	14:40:00	15:30:00	\N
1705	\N	2A1A	E302	UES012	T	\N	TUESDAY	2	08:50:00	09:40:00	\N
1710	\N	2A1A	E302	UCH301	T	RKG	TUESDAY	9	14:40:00	15:30:00	\N
1711	2A1	\N	E302	UCS321	L	\N	TUESDAY	10	15:30:00	16:20:00	\N
1712	2A1	\N	\N	ASK	L	\N	TUESDAY	11	16:20:00	17:10:00	\N
1720	2A1	\N	\N	ASK	L	\N	WEDNESDAY	12	17:10:00	18:00:00	\N
1724	2B1	\N	\N	LAB-2	L	HSC	FRIDAY	6	12:10:00	13:00:00	\N
1726	\N	2B1B	F104	UCE312	T	\N	MONDAY	4	10:30:00	11:20:00	\N
1659	2U1	\N	E303	UCC302	L	SCH	MONDAY	5	11:20:00	12:10:00	\N
1660	2U1	\N	E303	UCC306	L	TPK	MONDAY	6	12:10:00	13:00:00	\N
1728	2B1	\N	F104	UMA035	L	SJK	MONDAY	6	12:10:00	13:00:00	\N
1706	2A1	\N	E302	UCH306	L	NS	TUESDAY	3	09:40:00	10:30:00	\N
1707	2A1	\N	E302	UCH301	L	RKG	TUESDAY	4	10:30:00	11:20:00	\N
1671	2U1	\N	E303	UCC306	L	TPK	TUESDAY	4	10:30:00	11:20:00	\N
1708	2A1	\N	E302	UCH302	L	JPK	TUESDAY	5	11:20:00	12:10:00	\N
1672	2U1	\N	E303	UMA303	L	NB	TUESDAY	5	11:20:00	12:10:00	\N
1709	2A1	\N	E302	UCH409	L	VP	TUESDAY	6	12:10:00	13:00:00	\N
1645	2G1	\N	B303	UCH301	L	HH	TUESDAY	6	12:10:00	13:00:00	\N
1673	2U1	\N	LP109	UCC305	L	SHR	TUESDAY	8	13:50:00	14:40:00	\N
1646	2G1	\N	B303	UBT307	L	DS	WEDNESDAY	2	08:50:00	09:40:00	\N
1713	2A1	\N	E302	UCH302	L	JPK	WEDNESDAY	3	09:40:00	10:30:00	\N
1647	2G1	\N	B303	UBT308	L	OVQ	WEDNESDAY	3	09:40:00	10:30:00	\N
1714	2A1	\N	E302	UES012	L	BCM	WEDNESDAY	4	10:30:00	11:20:00	\N
1648	2G1	\N	B303	UBT309	L	MKB	WEDNESDAY	4	10:30:00	11:20:00	\N
1678	2U1	\N	E303	UCC302	L	SCH	WEDNESDAY	4	10:30:00	11:20:00	\N
1715	2A1	\N	E302	UCH306	L	NS	WEDNESDAY	5	11:20:00	12:10:00	\N
1649	2G1	\N	B303	UBT310	L	SS	WEDNESDAY	5	11:20:00	12:10:00	\N
1679	2U1	\N	E303	UMA303	L	NB	WEDNESDAY	5	11:20:00	12:10:00	\N
1716	2A1	\N	E302	UCH301	L	RKG	WEDNESDAY	6	12:10:00	13:00:00	\N
1697	2A1	\N	E302	UCH307	L	HPB	THURSDAY	3	09:40:00	10:30:00	\N
1664	2U1	\N	E303	UCC302	L	SCH	THURSDAY	3	09:40:00	10:30:00	\N
1698	2A1	\N	E302	UES012	L	BCM	THURSDAY	4	10:30:00	11:20:00	\N
1665	2U1	\N	E303	UCC306	L	TPK	THURSDAY	4	10:30:00	11:20:00	\N
1699	2A1	\N	E302	UCH409	L	VP	THURSDAY	5	11:20:00	12:10:00	\N
1666	2U1	\N	E303	UMA303	L	NB	THURSDAY	5	11:20:00	12:10:00	\N
1667	2U1	\N	LP109	UCC305	L	SHR	THURSDAY	8	13:50:00	14:40:00	\N
1721	2B1	\N	F104	UCE308	L	DAS	FRIDAY	2	08:50:00	09:40:00	\N
1683	2A1	\N	E302	UCH307	L	HPB	FRIDAY	3	09:40:00	10:30:00	\N
1684	2A1	\N	E302	UCH302	L	JPK	FRIDAY	4	10:30:00	11:20:00	\N
1685	2A1	\N	E302	UCH301	L	RKG	FRIDAY	5	11:20:00	12:10:00	\N
1686	2A1	\N	E302	UCH306	L	NS	FRIDAY	6	12:10:00	13:00:00	\N
1730	\N	2B1B	F104	UCE310	T	SJS	MONDAY	9	14:40:00	15:30:00	\N
1731	2B1	\N	LT101	UTD003	L	\N	MONDAY	10	15:30:00	16:20:00	\N
1732	2B1	\N	\N	SSS	L	\N	MONDAY	11	16:20:00	17:10:00	\N
1754	\N	2R1A	E202	UHUXX2	P	\N	FRIDAY	3	09:40:00	11:20:00	\N
1771	\N	2R1A	L430	UCTXX3	P	SHS	THURSDAY	3	09:40:00	11:20:00	\N
1772	\N	2R1B	L104	UCTXX2	P	SHR	THURSDAY	3	09:40:00	11:20:00	\N
1800	\N	2C1A	L004	UCS301	P	SNH-RA	FRIDAY	5	11:20:00	13:00:00	\N
1801	\N	2C1B	L010	UTA018	P	\N	FRIDAY	5	11:20:00	13:00:00	\N
1740	\N	2B1A	F104	UCE312	T	\N	TUESDAY	6	12:10:00	13:00:00	\N
1802	\N	2C1F	G201	UMA021	P	TA3	FRIDAY	5	11:20:00	13:00:00	\N
1748	\N	2B1C	F104	UCE312	T	\N	WEDNESDAY	8	13:50:00	14:40:00	\N
1749	\N	2B1C	F104	UCE310	T	SJS	WEDNESDAY	9	14:40:00	15:30:00	\N
1750	2B1	\N	\N	LAB-2	L	HSC	WEDNESDAY	9	14:40:00	15:30:00	\N
1751	\N	2B1A	F104	UCE310	T	SJS	WEDNESDAY	10	15:30:00	16:20:00	\N
1755	2R1	\N	\N	RR	L	\N	FRIDAY	4	10:30:00	11:20:00	\N
1804	\N	2C1G	F314	UTA016	P	\N	FRIDAY	5	11:20:00	13:00:00	Second Week
1806	\N	2C1H	F315	UTA016	P	\N	FRIDAY	5	11:20:00	13:00:00	Second Week
1759	\N	2R1A	LP109	UCT301	T	AKU	MONDAY	2	08:50:00	09:40:00	\N
1729	\N	2B1A	G203	UMA035	P	SJK	MONDAY	8	13:50:00	15:30:00	\N
1741	\N	2B1C	C218	UCE306	P	VVK	TUESDAY	8	13:50:00	15:30:00	\N
1747	\N	2B1A	C218	UCC306	P	HSC	WEDNESDAY	8	13:50:00	15:30:00	\N
1764	\N	2R1C	L430	UCTXX3	P	SHS	MONDAY	8	13:50:00	15:30:00	\N
1782	\N	2R1A	L206	UCTXX1	P	ASM	TUESDAY	8	13:50:00	15:30:00	\N
1792	\N	2R1B	L206	UCTXX1	P	ASM	WEDNESDAY	8	13:50:00	15:30:00	\N
1742	\N	2B1B	H108	UCE310	P	SJS	TUESDAY	10	15:30:00	17:10:00	\N
1752	\N	2B1B	W123	UCE312	P	SHG	WEDNESDAY	10	15:30:00	17:10:00	\N
1765	\N	2R1A	L104	UXTXX2	P	VIN	MONDAY	10	15:30:00	17:10:00	\N
1766	\N	2R1B	L103	UCT203	P	RIR	MONDAY	10	15:30:00	17:10:00	\N
1779	\N	2R1B	LP109	UCT301	T	AKU	TUESDAY	2	08:50:00	09:40:00	\N
1767	\N	2R1C	E101	UHU012	P	\N	MONDAY	10	15:30:00	17:10:00	\N
1776	\N	2R1A	C309	UHU012	P	SPK	THURSDAY	10	15:30:00	17:10:00	\N
1777	\N	2R1C	L207	UCTXX1	P	ASM	THURSDAY	10	15:30:00	17:10:00	\N
1783	\N	2R1B	E101	UHU012	P	\N	TUESDAY	10	15:30:00	17:10:00	\N
1784	\N	2R1C	L104	UCTXX2	P	VIN	TUESDAY	10	15:30:00	17:10:00	\N
254	\N	1C1B	H222	UES013	P	TA8	WEDNESDAY	1	08:00:00	09:40:00	First Week
1803	\N	2C1G	F314	UTA016	P	RKD	FRIDAY	5	11:20:00	13:00:00	First Week
1805	\N	2C1H	F315	UTA016	P	DG	FRIDAY	5	11:20:00	13:00:00	First Week
1810	\N	2C1D	F111	UCS405	T	JAS	FRIDAY	10	15:30:00	16:20:00	\N
1813	\N	2C1A	F110	UCS405	T	JAS	MONDAY	4	10:30:00	11:20:00	\N
1739	2B1	\N	F104	UMA035	L	SJK	TUESDAY	5	11:20:00	12:10:00	\N
1745	2B1	\N	F104	UCE312	L	SHG	WEDNESDAY	4	10:30:00	11:20:00	\N
1746	2B1	\N	F104	UCE310	L	SJS	WEDNESDAY	5	11:20:00	12:10:00	\N
1753	2B1	\N	\N	LAB(W1	L	SHG	WEDNESDAY	11	16:20:00	17:10:00	\N
1733	2B1	\N	F104	UCE308	L	DAS	THURSDAY	3	09:40:00	10:30:00	\N
1734	2B1	\N	F104	UCE312	L	SHG	THURSDAY	4	10:30:00	11:20:00	\N
1735	2B1	\N	F104	UCE310	L	SJS	THURSDAY	5	11:20:00	12:10:00	\N
1760	2R1	\N	LP109	UCT301	L	AKU	MONDAY	3	09:40:00	10:30:00	\N
1761	2R1	\N	LP109	UCTXX2	L	VIN	MONDAY	4	10:30:00	11:20:00	\N
1814	2C1	\N	LT102	UCS405	L	AAD	MONDAY	5	11:20:00	12:10:00	\N
1762	2R1	\N	LP109	UCT203	L	RIR	MONDAY	5	11:20:00	12:10:00	\N
1815	2C1	\N	LT102	UMA021	L	SPNP	MONDAY	6	12:10:00	13:00:00	\N
1763	2R1	\N	LP109	UCTXX1	L	ASM	MONDAY	6	12:10:00	13:00:00	\N
1768	2R1	\N	\N	SPK	L	RIR	MONDAY	11	16:20:00	17:10:00	\N
1780	2R1	\N	LP109	UCT301	L	AKU	TUESDAY	3	09:40:00	10:30:00	\N
1781	2R1	\N	LP109	UCTXX2	L	VIN	TUESDAY	4	10:30:00	11:20:00	\N
1785	2R1	\N	\N	SPK	L	VIN	TUESDAY	11	16:20:00	17:10:00	\N
1787	2R1	\N	LP109	UCT301	L	AKU	WEDNESDAY	2	08:50:00	09:40:00	\N
1788	2R1	\N	LP109	UCT301	L	AKU	WEDNESDAY	3	09:40:00	10:30:00	\N
1789	2R1	\N	LP109	UCTXX2	L	VIN	WEDNESDAY	4	10:30:00	11:20:00	\N
1790	2R1	\N	LP109	UCT203	L	RIR	WEDNESDAY	5	11:20:00	12:10:00	\N
1769	2R1	\N	LP105	UHUXX2	L	RR	THURSDAY	1	08:00:00	08:50:00	\N
1770	2R1	\N	LP105	UHUXX2	L	RR	THURSDAY	2	08:50:00	09:40:00	\N
1773	2R1	\N	E101	UHU012	L	SPK	THURSDAY	7	13:00:00	13:50:00	\N
1774	2R1	\N	E101	UCTXX1	L	ASM	THURSDAY	8	13:50:00	14:40:00	\N
1775	2R1	\N	E101	UCTXX3	L	SHS	THURSDAY	9	14:40:00	15:30:00	\N
1798	2C1	\N	LT102	UCS303	L	GAS	FRIDAY	3	09:40:00	10:30:00	\N
1799	2C1	\N	LT102	UTA018	L	SRR	FRIDAY	4	10:30:00	11:20:00	\N
1756	2R1	\N	LP109	UCT203	L	RIR	FRIDAY	5	11:20:00	12:10:00	\N
1757	2R1	\N	LP109	UCTXX3	L	ASH	FRIDAY	6	12:10:00	13:00:00	\N
1807	2C1	\N	LT102	UCS301	L	SIK	FRIDAY	8	13:50:00	14:40:00	\N
1808	2C1	\N	LT102	UMA021	L	SPNP	FRIDAY	9	14:40:00	15:30:00	\N
1758	2R1	\N	LP108	UHUXX2	L	RR	FRIDAY	10	15:30:00	16:20:00	\N
1820	\N	2C1E	F110	UCS405	T	CHK-RA	MONDAY	9	14:40:00	15:30:00	\N
1821	\N	2C1F	F111	UCS405	T	RVK	MONDAY	9	14:40:00	15:30:00	\N
1826	\N	2C1G	F111	UCS405	T	RVK	THURSDAY	3	09:40:00	10:30:00	\N
1833	\N	2C1A	G203	UMA021	P	TA1	TUESDAY	1	08:00:00	09:40:00	\N
1856	\N	2C1A	L209	UTA018	P	\N	WEDNESDAY	3	09:40:00	11:20:00	\N
1857	\N	2C1B	L004	UCS301	P	DKA-RA	WEDNESDAY	3	09:40:00	11:20:00	\N
1858	\N	2C1C	G204	UMA021	P	TA4	WEDNESDAY	3	09:40:00	11:20:00	\N
1839	\N	2C1H	F110	UCS405	T	JAS	TUESDAY	2	08:50:00	09:40:00	\N
1859	\N	2C1D	G201	UMA021	P	PRO	WEDNESDAY	3	09:40:00	11:20:00	\N
1871	\N	2C2B	G309	UMA021	P	TA22	FRIDAY	3	09:40:00	11:20:00	\N
1860	\N	2C1C	F110	UCS405	T	AAD	WEDNESDAY	7	13:00:00	13:50:00	\N
1872	\N	2C2E	L201	UCS303	P	SHI	FRIDAY	3	09:40:00	11:20:00	\N
1889	\N	2C2A	L011	UTA018	P	SFL-RA	THURSDAY	3	09:40:00	11:20:00	\N
1863	\N	2C1B	F111	UCS405	T	VSL	WEDNESDAY	10	15:30:00	16:20:00	\N
1890	\N	2C2C	G201	UMA021	P	MH	THURSDAY	3	09:40:00	11:20:00	\N
1891	\N	2C2D	G309	UMA021	P	TA29	THURSDAY	3	09:40:00	11:20:00	\N
1827	\N	2C1A	L202	UCS303	P	ABN-RA	THURSDAY	5	11:20:00	13:00:00	\N
1828	\N	2C1E	L301	UCS301	P	KRK-RA	THURSDAY	5	11:20:00	13:00:00	\N
1882	\N	2C2C	F111	UCS405	T	SNL-RA	MONDAY	3	09:40:00	10:30:00	\N
1842	\N	2C1C	L004	UCS301	P	SNH-RA	TUESDAY	5	11:20:00	13:00:00	\N
1843	\N	2C1D	L005	UCS301	P	KAP	TUESDAY	5	11:20:00	13:00:00	\N
1853	\N	2C1B	C212	UTA016	P	DG	TUESDAY	10	15:30:00	17:10:00	Second Week
1886	\N	2C2A	F110	UCS405	T	CHK-RA	MONDAY	10	15:30:00	16:20:00	\N
1845	\N	2C1E	F314	UTA016	P	\N	TUESDAY	5	11:20:00	13:00:00	Second Week
1897	\N	2C2C	F314	UTA016	P	SUD	THURSDAY	10	15:30:00	17:10:00	First Week
1895	\N	2C2B	F111	UCS405	T	VSL	THURSDAY	7	13:00:00	13:50:00	\N
1884	2C2	\N	LT403	UCS301	L	RMT	MONDAY	8	13:50:00	14:40:00	\N
1885	2C2	\N	LT403	UTA018	L	SES	MONDAY	9	14:40:00	15:30:00	\N
1840	2C1	\N	LT102	UCS303	L	GAS	TUESDAY	3	09:40:00	10:30:00	\N
1841	2C1	\N	LT102	UCS301	L	SIK	TUESDAY	4	10:30:00	11:20:00	\N
1855	2C1	\N	LT102	UTA018	L	SRR	WEDNESDAY	2	08:50:00	09:40:00	\N
1861	2C1	\N	LT102	UCS301	L	SIK	WEDNESDAY	8	13:50:00	14:40:00	\N
1862	2C1	\N	LT102	UCS405	L	AAD	WEDNESDAY	9	14:40:00	15:30:00	\N
1887	2C2	\N	LT403	UCS303	L	ASN	THURSDAY	1	08:00:00	08:50:00	\N
1888	2C2	\N	LT403	UCS405	L	JAS	THURSDAY	2	08:50:00	09:40:00	\N
1829	2C1	\N	LT102	UMA021	L	SPNP	THURSDAY	8	13:50:00	14:40:00	\N
1830	2C1	\N	LT102	UCS405	L	AAD	THURSDAY	9	14:40:00	15:30:00	\N
1831	2C1	\N	LT102	UTA018	L	SRR	THURSDAY	10	15:30:00	16:20:00	\N
1832	2C1	\N	LT102	UCS303	L	GAS	THURSDAY	11	16:20:00	17:10:00	\N
1874	2C2	\N	LT403	UTA018	L	SES	FRIDAY	8	13:50:00	14:40:00	\N
1875	2C2	\N	LT403	UMA021	L	SDN	FRIDAY	9	14:40:00	15:30:00	\N
1876	2C2	\N	LT403	UCS303	L	ASN	FRIDAY	10	15:30:00	16:20:00	\N
1877	2C2	\N	LT403	UCS405	L	JAS	FRIDAY	11	16:20:00	17:10:00	\N
1847	\N	2C1F	F315	UTA016	P	\N	TUESDAY	5	11:20:00	13:00:00	Second Week
1848	\N	2C1H	L202	UCS303	P	PRC-RA	TUESDAY	5	11:20:00	13:00:00	\N
1873	\N	2C2D	L003	UTA018	P	SES	FRIDAY	5	11:20:00	13:00:00	\N
1892	\N	2C2C	L011	UTA018	P	\N	THURSDAY	5	11:20:00	13:00:00	\N
1844	\N	2C1E	F314	UTA016	P	APS	TUESDAY	5	11:20:00	13:00:00	First Week
1846	\N	2C1F	F315	UTA016	P	NK	TUESDAY	5	11:20:00	13:00:00	First Week
1850	\N	2C1A	F314	UTA016	P	VG	TUESDAY	10	15:30:00	17:10:00	First Week
1819	\N	2C1D	F315	UTA016	P	\N	MONDAY	8	13:50:00	15:30:00	Second Week
1849	\N	2C1F	L011	UTA018	P	GUK-RA	TUESDAY	8	13:50:00	15:30:00	\N
1896	\N	2C2B	L202	UCS303	P	JDN	THURSDAY	8	13:50:00	15:30:00	\N
1822	\N	2C1E	L004	UCS668	P	JHB	MONDAY	10	15:30:00	17:10:00	\N
1823	\N	2C1F	L005	UCS301	P	GVR	MONDAY	10	15:30:00	17:10:00	\N
1869	\N	2C2A	FIST(G307)	UMA021	P	TA3	FRIDAY	3	09:40:00	11:20:00	First Week
1851	\N	2C1A	F314	UTA016	P	\N	TUESDAY	10	15:30:00	17:10:00	Second Week
1870	\N	2C2A	FIST(G307)	UMA021	P	TA4	FRIDAY	3	09:40:00	11:20:00	Second Week
1864	\N	2C1E	L201	UCS303	P	VAP	WEDNESDAY	10	15:30:00	17:10:00	\N
1865	\N	2C1F	L202	UCS303	P	NDH	WEDNESDAY	10	15:30:00	17:10:00	\N
1866	\N	2C1G	L206	UTA018	P	\N	WEDNESDAY	10	15:30:00	17:10:00	\N
1867	\N	2C1H	L011	UTA018	P	SES	WEDNESDAY	10	15:30:00	17:10:00	\N
1898	\N	2C2C	F314	UTA016	P	\N	THURSDAY	10	15:30:00	17:10:00	Second Week
1816	\N	2C1C	F314	UTA016	P	KL	MONDAY	8	13:50:00	15:30:00	First Week
1817	\N	2C1C	B204	UTA016	P	AMJ	MONDAY	8	13:50:00	15:30:00	Second Week
1818	\N	2C1D	F315	UTA016	P	VKS	MONDAY	8	13:50:00	15:30:00	First Week
1852	\N	2C1B	F315	UTA016	P	DKJ	TUESDAY	10	15:30:00	17:10:00	First Week
1824	2C1	\N	LT102	UTA016	L	\N	MONDAY	12	17:10:00	18:00:00	Second Week
1916	\N	2C2E	G309	UMA021	P	FM	WEDNESDAY	1	08:00:00	09:40:00	\N
1903	\N	2C2A	L004	UCS301	P	VSH	TUESDAY	3	09:40:00	11:20:00	\N
1904	\N	2C2B	L005	UCS301	P	JOT	TUESDAY	3	09:40:00	11:20:00	\N
1905	\N	2C2E	L206	UCS301	P	YSH-RA	TUESDAY	3	09:40:00	11:20:00	\N
1917	\N	2C2A	L004	UCS301	P	VSH	WEDNESDAY	3	09:40:00	11:20:00	\N
1910	\N	2C2E	F111	UCS405	T	CHK-RA	TUESDAY	10	15:30:00	16:20:00	\N
1919	\N	2C2D	F110	UCS405	T	ADT	WEDNESDAY	3	09:40:00	10:30:00	\N
1918	\N	2C2B	L005	UCS301	P	JOT	WEDNESDAY	3	09:40:00	11:20:00	\N
1925	\N	2C3A	L004	UCS301	P	SHU-RA	FRIDAY	3	09:40:00	11:20:00	\N
1926	\N	2C3B	L005	UCS301	P	KAP	FRIDAY	3	09:40:00	11:20:00	\N
1927	\N	2C3E	L202	UCS303	P	ASN	FRIDAY	3	09:40:00	11:20:00	\N
1933	\N	2C3A	L011	UTA018	P	\N	MONDAY	3	09:40:00	11:20:00	\N
1935	\N	2C3C	G307	UMA021	P	TA5	MONDAY	3	09:40:00	11:20:00	\N
1943	\N	2C3A	G307	UMA021	P	TA6	THURSDAY	3	09:40:00	11:20:00	\N
1944	\N	2C3B	L201	UCS303	P	SHD	THURSDAY	3	09:40:00	11:20:00	\N
1945	\N	2C3C	L202	UCS303	P	GAS	THURSDAY	3	09:40:00	11:20:00	\N
1934	\N	2C3B	F110	UCS405	T	CHK-RA	MONDAY	3	09:40:00	10:30:00	\N
1946	\N	2C3D	L208	UTA018	P	\N	THURSDAY	3	09:40:00	11:20:00	\N
1967	\N	2C3B	L011	UTA018	P	SRR	WEDNESDAY	5	11:20:00	13:00:00	\N
1972	\N	2C3E	PG(G201)	UMA021	P	TA1	WEDNESDAY	5	11:20:00	13:00:00	First Week
1941	\N	2C3A	F110	UCS405	T	VSL	THURSDAY	2	08:50:00	09:40:00	\N
1942	\N	2C3C	F111	UCS405	T	RVK	THURSDAY	2	08:50:00	09:40:00	\N
1949	\N	2C3E	F111	UCS405	T	NAD-RA	THURSDAY	10	15:30:00	16:20:00	\N
1973	\N	2C3E	PG(G201)	UMA021	P	TA2	WEDNESDAY	5	11:20:00	13:00:00	Second Week
1970	\N	2C3D	C212	UTA016	P	\N	WEDNESDAY	5	11:20:00	13:00:00	First Week
1899	\N	2C2D	F315	UTA016	P	NG	THURSDAY	10	15:30:00	17:10:00	First Week
1964	\N	2C3D	F111	UCS405	T	NAD-RA	WEDNESDAY	2	08:50:00	09:40:00	\N
1930	\N	2C3B	G307	UMA021	P	TA7	FRIDAY	8	13:50:00	15:30:00	\N
1979	\N	2C4C	F110	UCS405	T	ADT	FRIDAY	3	09:40:00	10:30:00	\N
1980	\N	2C4B	F111	UCS405	T	NNA	FRIDAY	4	10:30:00	11:20:00	\N
1900	\N	2C2D	F315	UTA016	P	\N	THURSDAY	10	15:30:00	17:10:00	Second Week
1932	2C3	\N	LT301	UCS405	L	VSL	MONDAY	2	08:50:00	09:40:00	\N
1936	2C3	\N	LT401	UTA018	L	NEG	MONDAY	7	13:00:00	13:50:00	\N
1937	2C3	\N	LT401	UMA021	L	PRO	MONDAY	8	13:50:00	14:40:00	\N
1938	2C3	\N	LT401	UCS303	L	VAP	MONDAY	9	14:40:00	15:30:00	\N
1901	2C2	\N	LT403	UTA018	L	SES	TUESDAY	1	08:00:00	08:50:00	\N
1902	2C2	\N	LT403	UMA021	L	SPN	TUESDAY	2	08:50:00	09:40:00	\N
1906	2C2	\N	LT303	UCS405	L	JAS	TUESDAY	7	13:00:00	13:50:00	\N
1952	2C3	\N	LT301	UCS320	L	JPK	TUESDAY	7	13:00:00	13:50:00	First Week
1907	2C2	\N	LT303	UCS301	L	RMT	TUESDAY	8	13:50:00	14:40:00	\N
1953	2C3	\N	LT301	UCS301	L	KAP	TUESDAY	8	13:50:00	14:40:00	\N
1908	2C2	\N	LT303	UCS303	L	ASN	TUESDAY	9	14:40:00	15:30:00	\N
1954	2C3	\N	LT301	UCS303	L	VAP	TUESDAY	9	14:40:00	15:30:00	\N
1966	2C3	\N	LT301	UCS405	L	VSL	WEDNESDAY	4	10:30:00	11:20:00	\N
1920	2C2	\N	LT302	UCS301	L	RMT	WEDNESDAY	5	11:20:00	12:10:00	\N
1921	2C2	\N	LT302	UMA021	L	SPN	WEDNESDAY	6	12:10:00	13:00:00	\N
1974	2C3	\N	LT301	UMA021	L	PRO	WEDNESDAY	10	15:30:00	16:20:00	\N
1922	2C2	\N	LT101	UTA016	L	DG	WEDNESDAY	11	16:20:00	17:10:00	\N
1975	2C3	\N	LT301	UTA018	L	NEG	WEDNESDAY	11	16:20:00	17:10:00	\N
1923	2C3	\N	LT302	UCS405	L	VSL	FRIDAY	1	08:00:00	08:50:00	\N
1924	2C3	\N	LT302	UTA018	L	NEG	FRIDAY	2	08:50:00	09:40:00	\N
1928	2C3	\N	LT301	UCS301	L	KAP	FRIDAY	5	11:20:00	12:10:00	\N
1929	2C3	\N	LT301	UMA021	L	PRO	FRIDAY	6	12:10:00	13:00:00	\N
1981	2C4	\N	LT301	UCS405	L	AAD	FRIDAY	7	13:00:00	13:50:00	\N
1909	\N	2C2D	L202	UCS303	P	ASN	TUESDAY	10	15:30:00	17:10:00	\N
1955	\N	2C3A	B204	UTA016	P	\N	TUESDAY	10	15:30:00	17:10:00	First Week
1958	\N	2C3B	C212	UTA016	P	\N	TUESDAY	10	15:30:00	17:10:00	Second Week
1959	\N	2C3C	L004	UCS301	P	VSH	TUESDAY	10	15:30:00	17:10:00	\N
1960	\N	2C3D	L005	UCS301	P	KAP	TUESDAY	10	15:30:00	17:10:00	\N
1939	2C3	\N	LT101	UTA016	L	\N	MONDAY	12	17:10:00	18:00:00	Second Week
1956	\N	2C3A	F314	UTA016	P	VG	TUESDAY	10	15:30:00	17:10:00	Second Week
1957	\N	2C3B	F315	UTA016	P	DKJ	TUESDAY	10	15:30:00	17:10:00	Second Week
1968	\N	2C3C	B204	UTA016	P	AMJ	WEDNESDAY	5	11:20:00	13:00:00	First Week
1969	\N	2C3C	F314	UTA016	P	APH	WEDNESDAY	5	11:20:00	13:00:00	Second Week
1971	\N	2C3D	F315	UTA016	P	MDM	WEDNESDAY	5	11:20:00	13:00:00	Second Week
1179	\N	1B4D	D112	UES101	P	PWS	TUESDAY	1	08:00:00	09:40:00	\N
1992	\N	2C4E	L003	UCS301	P	KRK-RA	MONDAY	3	09:40:00	11:20:00	\N
1984	\N	2C4A	F110	UCS405	T	NAD-RA	FRIDAY	10	15:30:00	16:20:00	\N
1989	2C4	\N	MAL-RA	LAV	L	\N	FRIDAY	11	16:20:00	17:10:00	\N
1996	\N	2C4A	C212	UTA016	P	\N	THURSDAY	3	09:40:00	11:20:00	First Week
1998	\N	2C4D	G204	UMA021	P	VK	THURSDAY	3	09:40:00	11:20:00	\N
2008	\N	2C4A	G201	UMA021	P	AJD	TUESDAY	3	09:40:00	11:20:00	\N
1999	\N	2C4D	L004	UCS301	P	RMT	THURSDAY	5	11:20:00	13:00:00	\N
2017	\N	2C4A	L004	UCS301	P	KRK-RA	WEDNESDAY	5	11:20:00	13:00:00	\N
2018	\N	2C4B	L201	UCS303	P	GAS	WEDNESDAY	5	11:20:00	13:00:00	\N
2019	\N	2C4C	L208	UTA018	P	SFL-RA	WEDNESDAY	5	11:20:00	13:00:00	\N
2021	\N	2C4E	L202	UCS303	P	MDY-RA	WEDNESDAY	5	11:20:00	13:00:00	\N
2030	\N	2C5A	L207	UCS303	P	ABN-RA	FRIDAY	5	11:20:00	13:00:00	\N
2031	\N	2C5C	L208	UTA018	P	PTK-RA	FRIDAY	5	11:20:00	13:00:00	\N
2032	\N	2C5E	C212	UTA016	P	\N	FRIDAY	5	11:20:00	13:00:00	First Week
2000	\N	2C4B	L004	UCS301	P	SIK	THURSDAY	8	13:50:00	15:30:00	\N
2020	\N	2C4D	F110	UCS405	T	SNL-RA	WEDNESDAY	5	11:20:00	12:10:00	\N
2027	\N	2C4E	F110	UCS405	T	NNA	WEDNESDAY	10	15:30:00	16:20:00	\N
2001	\N	2C4C	L005	UCS301	P	DKA-RA	THURSDAY	8	13:50:00	15:30:00	\N
2029	\N	2C5A	F110	UCS405	T	AAD	FRIDAY	4	10:30:00	11:20:00	\N
2034	\N	2C5B	F110	UCS405	T	NNA	FRIDAY	7	13:00:00	13:50:00	\N
2002	\N	2C4D	L011	UTA018	P	SFL-RA	THURSDAY	8	13:50:00	15:30:00	\N
2003	\N	2C4E	G307	UMA021	P	TA13	THURSDAY	8	13:50:00	15:30:00	\N
2042	\N	2C5C	F110	UCS405	T	CHK-RA	MONDAY	2	08:50:00	09:40:00	\N
2043	\N	2C5D	F111	UCS405	T	SNL-RA	MONDAY	2	08:50:00	09:40:00	\N
2022	\N	2C4B	G201	UMA021	P	SPNP	WEDNESDAY	8	13:50:00	15:30:00	\N
2025	\N	2C4E	C212	UTA016	P	\N	WEDNESDAY	8	13:50:00	15:30:00	First Week
2035	\N	2C5A	G204	UMA021	P	TA12	FRIDAY	8	13:50:00	15:30:00	\N
2036	\N	2C5B	L010	UTA018	P	GUK-RA	FRIDAY	8	13:50:00	15:30:00	\N
2056	\N	2C5E	F110	UCS405	T	JAS	THURSDAY	4	10:30:00	11:20:00	\N
2046	2C5	\N	LT402	UCS301	L	VSH	MONDAY	5	11:20:00	12:10:00	\N
1994	2C4	\N	LT301	UTA018	L	SBH	MONDAY	6	12:10:00	13:00:00	\N
2047	2C5	\N	LT402	UMA021	L	AK	MONDAY	6	12:10:00	13:00:00	\N
2051	2C5	\N	LT402	UCS303	L	RHL	MONDAY	10	15:30:00	16:20:00	\N
2052	2C5	\N	LT402	UTA018	L	LVD	MONDAY	11	16:20:00	17:10:00	\N
2006	2C4	\N	LT301	UTA018	L	SBH	TUESDAY	1	08:00:00	08:50:00	\N
2007	2C4	\N	LT301	UCS301	L	SUB	TUESDAY	2	08:50:00	09:40:00	\N
2010	2C4	\N	LT302	UCS320	L	JPK	TUESDAY	7	13:00:00	13:50:00	Second Week
2011	2C4	\N	LT302	UCS405	L	AAD	TUESDAY	8	13:50:00	14:40:00	\N
2012	2C4	\N	LT302	UCS303	L	SHD	TUESDAY	9	14:40:00	15:30:00	\N
2013	2C4	\N	LT302	UCS303	L	SHD	WEDNESDAY	1	08:00:00	08:50:00	\N
2015	2C4	\N	LT302	UMA021	L	MER	WEDNESDAY	3	09:40:00	10:30:00	\N
2016	2C4	\N	LT302	UCS405	L	AAD	WEDNESDAY	4	10:30:00	11:20:00	\N
2028	2C4	\N	LT102	UTA016	L	DG	WEDNESDAY	11	16:20:00	17:10:00	\N
2053	2C5	\N	LT302	UCS405	L	VSH	THURSDAY	1	08:00:00	08:50:00	\N
2054	2C5	\N	LT302	UCS303	L	NAA	THURSDAY	2	08:50:00	09:40:00	\N
2055	2C5	\N	LT302	UTA018	L	LVD	THURSDAY	3	09:40:00	10:30:00	\N
2004	2C4	\N	LT302	UCS301	L	SUB	THURSDAY	10	15:30:00	16:20:00	\N
2005	2C4	\N	LT302	UCS303	L	SHD	THURSDAY	11	16:20:00	17:10:00	\N
1982	2C4	\N	LT301	UMA021	L	MER	FRIDAY	8	13:50:00	14:40:00	\N
1983	2C4	\N	LT301	UCS301	L	SUB	FRIDAY	9	14:40:00	15:30:00	\N
2040	2C5	\N	LT301	UCS303	L	RHL	FRIDAY	10	15:30:00	16:20:00	\N
2041	2C5	\N	LT301	UCS405	L	NNA	FRIDAY	11	16:20:00	17:10:00	\N
1985	\N	2C4B	L208	UTA018	P	MAL-RA	FRIDAY	10	15:30:00	17:10:00	\N
1986	\N	2C4C	G203	UMA021	P	\N	FRIDAY	10	15:30:00	17:10:00	\N
1987	\N	2C4D	L202	UCS303	P	PRC-RA	FRIDAY	10	15:30:00	17:10:00	\N
1988	\N	2C4E	L010	UTA018	P	\N	FRIDAY	10	15:30:00	17:10:00	\N
1995	\N	2C4A	L202	UCS303	P	BAN-RA	MONDAY	10	15:30:00	17:10:00	\N
2023	\N	2C4D	B204	UTA016	P	AMJ	WEDNESDAY	8	13:50:00	15:30:00	First Week
2024	\N	2C4D	F313	UTA016	P	NK	WEDNESDAY	8	13:50:00	15:30:00	Second Week
2026	\N	2C4E	F315	UTA016	P	PKC	WEDNESDAY	8	13:50:00	15:30:00	Second Week
1997	\N	2C4A	F315	UTA016	P	RKS	THURSDAY	3	09:40:00	11:20:00	Second Week
2081	\N	2C6D	L207	UCS303	P	JDN	FRIDAY	1	08:00:00	09:40:00	\N
2065	\N	2C5B	G307	UMA021	P	FM	TUESDAY	3	09:40:00	11:20:00	\N
2076	\N	2C5E	L010	UTA018	P	GUK-RA	WEDNESDAY	3	09:40:00	11:20:00	\N
2083	\N	2C6A	L003	UCS301	P	SUB	FRIDAY	3	09:40:00	11:20:00	\N
2084	\N	2C6B	L207	UCS303	P	VAP	FRIDAY	3	09:40:00	11:20:00	\N
2085	\N	2C6D	L010	UTA018	P	\N	FRIDAY	3	09:40:00	11:20:00	\N
2086	\N	2C6E	L011	UTA018	P	HAS	FRIDAY	3	09:40:00	11:20:00	\N
2113	\N	2C6B	L003	UCS301	P	GYT-RA	THURSDAY	3	09:40:00	11:20:00	\N
2123	\N	2C6A	L011	UTA018	P	NEG	TUESDAY	3	09:40:00	11:20:00	\N
2124	\N	2C6C	L208	UTA018	P	SRR	TUESDAY	3	09:40:00	11:20:00	\N
2125	\N	2C6E	G203	UMA021	P	TA30	TUESDAY	3	09:40:00	11:20:00	\N
2144	\N	2C7A	G309	UMA021	P	TA27	MONDAY	3	09:40:00	11:20:00	\N
2145	\N	2C7B	L201	UCS303	P	MJU	MONDAY	3	09:40:00	11:20:00	\N
2103	\N	2C6C	F111	UCS405	T	NAA	MONDAY	5	11:20:00	12:10:00	\N
2146	\N	2C7C	L202	UCS303	P	SHI	MONDAY	3	09:40:00	11:20:00	\N
2147	\N	2C7D	L207	UCS303	P	ABN-RA	MONDAY	3	09:40:00	11:20:00	\N
2115	\N	2C6D	G307	UMA021	P	TA5	THURSDAY	5	11:20:00	13:00:00	\N
2114	\N	2C6B	F110	UCS405	T	AAD	THURSDAY	5	11:20:00	12:10:00	\N
2117	\N	2C6D	F110	UCS405	T	VSL	THURSDAY	9	14:40:00	15:30:00	\N
2118	\N	2C6E	F111	UCS405	T	NAD-RA	THURSDAY	9	14:40:00	15:30:00	\N
2066	\N	2C5A	B204	UTA016	P	\N	TUESDAY	8	13:50:00	15:30:00	First Week
2091	\N	2C6C	F314	UTA016	P	SPS	FRIDAY	10	15:30:00	17:10:00	Second Week
2093	\N	2C6D	F315	UTA016	P	VKS	FRIDAY	10	15:30:00	17:10:00	Second Week
2070	\N	2C5C	G203	UMA021	P	BHU	TUESDAY	8	13:50:00	15:30:00	\N
2071	\N	2C5E	L207	UCS303	P	MDY-RA	TUESDAY	8	13:50:00	15:30:00	\N
2130	\N	2C6A	F110	UCS405	T	NAD-RA	WEDNESDAY	9	14:40:00	15:30:00	\N
2116	\N	2C6A	L201	UCS303	P	PRC-RA	THURSDAY	8	13:50:00	15:30:00	\N
2128	\N	2C6B	G307	UMA021	P	MER	WEDNESDAY	8	13:50:00	15:30:00	\N
2129	\N	2C6C	L003	UCS301	P	SHU-RA	WEDNESDAY	8	13:50:00	15:30:00	\N
2139	\N	2C7A	L011	UTA018	P	SBH	FRIDAY	8	13:50:00	15:30:00	\N
2140	\N	2C7B	L208	UTA018	P	LVD	FRIDAY	8	13:50:00	15:30:00	\N
2141	\N	2C7D	L008	UTA018	P	\N	FRIDAY	8	13:50:00	15:30:00	\N
2090	\N	2C6C	B204	UTA016	P	\N	FRIDAY	10	15:30:00	17:10:00	First Week
2148	\N	2C7A	F110	UCS405	T	JAS	MONDAY	5	11:20:00	12:10:00	\N
2143	2C7	\N	LT302	UCS303	L	JDN	MONDAY	2	08:50:00	09:40:00	\N
2101	2C6	\N	LT301	UTA018	L	SRR	MONDAY	3	09:40:00	10:30:00	\N
2102	2C6	\N	LT301	UCS303	L	VAP	MONDAY	4	10:30:00	11:20:00	\N
2104	2C6	\N	LT301	UCS405	L	RVK	MONDAY	7	13:00:00	13:50:00	\N
2105	2C6	\N	LT301	UMA021	L	VK	MONDAY	8	13:50:00	14:40:00	\N
2106	2C6	\N	LT301	UCS301	L	MNP	MONDAY	9	14:40:00	15:30:00	\N
2121	2C6	\N	LT302	UCS405	L	RVK	TUESDAY	1	08:00:00	08:50:00	\N
2122	2C6	\N	LT302	UMA021	L	VK	TUESDAY	2	08:50:00	09:40:00	\N
2072	2C5	\N	LT301	UMA021	L	AK	TUESDAY	10	15:30:00	16:20:00	\N
2073	2C5	\N	LT301	UCS320	L	SAM	TUESDAY	11	16:20:00	17:10:00	Alternate Week
2074	2C5	\N	LT402	UCS303	L	RHL	WEDNESDAY	1	08:00:00	08:50:00	\N
2075	2C5	\N	LT402	UCS405	L	NNA	WEDNESDAY	2	08:50:00	09:40:00	\N
2126	2C6	\N	LT303	UMA021	L	VK	WEDNESDAY	5	11:20:00	12:10:00	\N
2127	2C6	\N	LT303	UCS301	L	MNP	WEDNESDAY	6	12:10:00	13:00:00	\N
2078	2C5	\N	LT301	UTA018	L	LVD	WEDNESDAY	8	13:50:00	14:40:00	\N
2079	2C5	\N	LT301	UMA021	L	AK	WEDNESDAY	9	14:40:00	15:30:00	\N
2131	2C6	\N	LT302	UTA018	L	SRR	WEDNESDAY	10	15:30:00	16:20:00	\N
2080	2C5	\N	LT102	UTA016	L	DG	WEDNESDAY	11	16:20:00	17:10:00	\N
2132	2C6	\N	LT302	UCS320	L	SAM	WEDNESDAY	11	16:20:00	17:10:00	Alternate Week
2119	2C6	\N	LT303	UCS303	L	VAP	THURSDAY	10	15:30:00	16:20:00	\N
2120	2C6	\N	LT303	UCS301	L	MNP	THURSDAY	11	16:20:00	17:10:00	\N
2135	2C7	\N	LT302	UMA021	L	BHU	FRIDAY	3	09:40:00	10:30:00	\N
2136	2C7	\N	LT302	UTA018	L	SBH	FRIDAY	4	10:30:00	11:20:00	\N
2137	2C7	\N	LT302	UCS405	L	ADT	FRIDAY	5	11:20:00	12:10:00	\N
2138	2C7	\N	LT302	UCS301	L	VSH	FRIDAY	6	12:10:00	13:00:00	\N
2087	2C6	\N	LT303	UCS405	L	RVK	FRIDAY	7	13:00:00	13:50:00	\N
2088	2C6	\N	LT303	UCS303	L	VAP	FRIDAY	8	13:50:00	14:40:00	\N
2089	2C6	\N	LT303	UTA018	L	SRR	FRIDAY	9	14:40:00	15:30:00	\N
2092	\N	2C6D	C212	UTA016	P	\N	FRIDAY	10	15:30:00	17:10:00	First Week
2067	\N	2C5A	F314	UTA016	P	DKS	TUESDAY	8	13:50:00	15:30:00	Second Week
2068	\N	2C5B	C212	UTA016	P	AMJ	TUESDAY	8	13:50:00	15:30:00	First Week
2069	\N	2C5B	F315	UTA016	P	ASL	TUESDAY	8	13:50:00	15:30:00	Second Week
2094	2C6	\N	LT101	UTA016	L	\N	FRIDAY	12	17:10:00	18:00:00	Second Week
255	\N	1C1B	H222	UES013	P	\N	WEDNESDAY	1	08:00:00	09:40:00	Second Week
2221	\N	2 TCD	W123	UES017	P	SSK	THURSDAY	2	08:50:00	10:30:00	\N
2174	\N	2C7C	L207	UTA018	P	YAD-RA	WEDNESDAY	3	09:40:00	11:20:00	\N
2164	\N	2C7B	G309	UMA021	P	BHU	TUESDAY	5	11:20:00	13:00:00	\N
2165	\N	2C7E	G307	UMA021	P	TA26	TUESDAY	5	11:20:00	13:00:00	\N
2177	\N	2C7D	G307	UMA021	P	RA1	WEDNESDAY	5	11:20:00	13:00:00	\N
2169	\N	2C7B	F110	UCS405	T	NAD-RA	TUESDAY	9	14:40:00	15:30:00	\N
2178	\N	2C7E	L005	UCS301	P	YSH	WEDNESDAY	5	11:20:00	13:00:00	\N
2191	\N	2C8A	B204	UTA016	P	\N	FRIDAY	5	11:20:00	13:00:00	First Week
2175	\N	2C7D	F110	UCS405	T	SNL-RA	WEDNESDAY	4	10:30:00	11:20:00	\N
2176	\N	2C7E	F111	UCS405	T	CHK-RA	WEDNESDAY	4	10:30:00	11:20:00	\N
2181	\N	2C7C	F111	UCS405	T	VSL	WEDNESDAY	9	14:40:00	15:30:00	\N
2193	\N	2C8B	G309	UMA021	P	BHU	FRIDAY	5	11:20:00	13:00:00	\N
2194	\N	2Q4A	L005	UCS301	P	DKA-RA	FRIDAY	5	11:20:00	13:00:00	\N
2195	\N	2Q4B	L003	UCS301	P	SURABHI SH	FRIDAY	5	11:20:00	13:00:00	\N
2189	\N	2Q4A	F109	UCS405	T	\N	FRIDAY	4	10:30:00	11:20:00	\N
2159	\N	2C7E	L208	UTA018	P	LVD	THURSDAY	8	13:50:00	15:30:00	\N
2166	\N	2C7A	L202	UCS301	P	HRM-RA	TUESDAY	8	13:50:00	15:30:00	\N
2167	\N	2C7C	G309	UMA021	P	SPNP	TUESDAY	8	13:50:00	15:30:00	\N
2168	\N	2C7D	L005	UCS301	P	KRK-RA	TUESDAY	8	13:50:00	15:30:00	\N
2179	\N	2C7A	L004	UCS301	P	TBH	WEDNESDAY	8	13:50:00	15:30:00	\N
2180	\N	2C7B	L005	UCS301	P	RMT	WEDNESDAY	8	13:50:00	15:30:00	\N
2211	\N	2C8B	L202	UCS303	P	SHI	MONDAY	8	13:50:00	15:30:00	\N
2212	\N	2Q4A	L207	UCS303	P	HRM-RA	MONDAY	8	13:50:00	15:30:00	\N
2152	\N	2C7D	B204	UTA016	P	\N	MONDAY	10	15:30:00	17:10:00	First Week
2224	\N	2 TCD	F111	UES017	T	KKH	THURSDAY	5	11:20:00	12:10:00	\N
2154	\N	2C7E	C202	UTA016	P	\N	MONDAY	10	15:30:00	17:10:00	First Week
2208	2C8	\N	E205	UMA021	L	AJD	MONDAY	4	10:30:00	11:20:00	\N
2209	2C8	\N	E205	UCS405	L	AAD	MONDAY	5	11:20:00	12:10:00	\N
2210	2C8	\N	E205	UCS301	L	SPNP	MONDAY	6	12:10:00	13:00:00	\N
2150	2C7	\N	LT402	UCS405	L	ADT	MONDAY	8	13:50:00	14:40:00	\N
2151	2C7	\N	LT402	UCS301	L	HAS	MONDAY	9	14:40:00	15:30:00	\N
2170	2C7	\N	LT303	UCS405	L	ADT	TUESDAY	10	15:30:00	16:20:00	\N
2171	2C7	\N	LT303	UCS303	L	JDN	TUESDAY	11	16:20:00	17:10:00	\N
2182	2C7	\N	LT303	UMA021	L	BHU	WEDNESDAY	10	15:30:00	16:20:00	\N
2183	2C7	\N	LT303	UCS301	L	VSH	WEDNESDAY	11	16:20:00	17:10:00	\N
2156	2C7	\N	LT301	UCS303	L	JDN	THURSDAY	1	08:00:00	08:50:00	\N
2219	2C8	\N	ACTIVITY SPACE 2	UTA036	L	ACTIVITY SPACE 2	THURSDAY	1	08:00:00	08:50:00	\N
2157	2C7	\N	LT301	UMA021	L	BHU	THURSDAY	2	08:50:00	09:40:00	\N
2158	2C7	\N	LT301	UTA018	L	SBH	THURSDAY	3	09:40:00	10:30:00	\N
2222	2C8	\N	E205	UCS301	L	SSK	THURSDAY	3	09:40:00	10:30:00	\N
2223	2C8	\N	E205	UMA021	L	KKH	THURSDAY	4	10:30:00	11:20:00	\N
2226	2C8	\N	E205	UCS303	L	KKH	THURSDAY	5	11:20:00	12:10:00	\N
2227	2C8	\N	E205	UCS320	L	HSC	THURSDAY	6	12:10:00	13:00:00	Alternate Week
2228	2C8	\N	LT102	UMA021	L	SPNP	THURSDAY	8	13:50:00	14:40:00	\N
2229	2C8	\N	LT102	UCS405	L	AAD	THURSDAY	9	14:40:00	15:30:00	\N
2187	2C8	\N	LT102	UCS510	L	GDS	FRIDAY	2	08:50:00	09:40:00	\N
2188	2C8	\N	LT102	UCS303	L	HSC	FRIDAY	3	09:40:00	10:30:00	\N
2190	2C8	\N	LT102	UCS405	L	SRR	FRIDAY	4	10:30:00	11:20:00	\N
2196	2C8	\N	LT302	UCS320	L	SAM	FRIDAY	7	13:00:00	13:50:00	\N
2197	2C8	\N	E205	UCS405	L	SIK	FRIDAY	8	13:50:00	14:40:00	\N
2198	2C8	\N	E205	UTA018	L	SPNP	FRIDAY	9	14:40:00	15:30:00	\N
2160	\N	2C7A	B204	UTA016	P	\N	THURSDAY	10	15:30:00	17:10:00	First Week
2162	\N	2C7B	C212	UTA016	P	\N	THURSDAY	10	15:30:00	17:10:00	First Week
2153	\N	2C7D	F314	UTA016	P	DKJ	MONDAY	10	15:30:00	17:10:00	Second Week
2155	\N	2C7E	F315	UTA016	P	AMG	MONDAY	10	15:30:00	17:10:00	Second Week
2215	2C8	\N	LT102	UTA016	L	\N	MONDAY	12	17:10:00	18:00:00	Second Week
2161	\N	2C7A	F314	UTA016	P	SUD	THURSDAY	10	15:30:00	17:10:00	Second Week
2163	\N	2C7B	F315	UTA016	P	NG	THURSDAY	10	15:30:00	17:10:00	Second Week
2192	\N	2C8A	F314	UTA016	P	RKD	FRIDAY	5	11:20:00	13:00:00	Second Week
2199	\N	2 TCD	ACTIVITY SPACE 2	UTA036	P	SK	FRIDAY	10	15:30:00	17:10:00	First Week
2231	\N	2 TCD	LP109	UES009	T	\N	THURSDAY	11	16:20:00	17:10:00	\N
2238	\N	2C8A	F111	UCS405	T	ADT	TUESDAY	4	10:30:00	11:20:00	\N
272	\N	1D1E	G312	UPH013	P	\N	MONDAY	1	08:00:00	09:40:00	\N
2253	\N	2 TCD	F110	UCS405	T	NAD-RA	WEDNESDAY	1	08:00:00	08:50:00	\N
2254	\N	2 UNSW	F110	UCS405	T	NAD-RA	WEDNESDAY	1	08:00:00	08:50:00	\N
2255	\N	2 UOQ	F110	UCS405	T	NAD-RA	WEDNESDAY	1	08:00:00	08:50:00	\N
2257	\N	2C8B	F110	UCS405	T	ADT	WEDNESDAY	2	08:50:00	09:40:00	\N
2259	\N	2 TCD	ACTIVITY SPACE 2	UTA036	P	VPR	WEDNESDAY	3	09:40:00	11:20:00	First Week
2260	\N	2 TCD	ACTIVITY SPACE 2	UTA036	P	SPP	WEDNESDAY	3	09:40:00	11:20:00	Second Week
2261	\N	2 UNSW	ACTIVITY SPACE 2	UTA036	P	VPR	WEDNESDAY	3	09:40:00	11:20:00	First Week
2262	\N	2 UNSW	ACTIVITY SPACE 2	UTA036	P	SPP	WEDNESDAY	3	09:40:00	11:20:00	Second Week
2281	\N	2Q1A	F110	UCS405	T	ADT	FRIDAY	2	08:50:00	09:40:00	\N
2287	\N	2Q1A	G201	UMA021	P	TA4	MONDAY	3	09:40:00	11:20:00	\N
2240	\N	2 UOQ	L206	UCS303	P	ISR-RA	TUESDAY	5	11:20:00	13:00:00	\N
2241	\N	2C8A	L208	UTA018	P	JSR-CRA	TUESDAY	5	11:20:00	13:00:00	\N
2242	\N	2C8B	L011	UTA018	P	SES	TUESDAY	5	11:20:00	13:00:00	\N
2243	\N	2Q4B	L209	UCS303	P	\N	TUESDAY	5	11:20:00	13:00:00	\N
2284	\N	2Q1B	L202	UCS303	P	MJU	FRIDAY	5	11:20:00	13:00:00	\N
2299	\N	2Q1C	F110	UCS405	T	JAS	THURSDAY	7	13:00:00	13:50:00	\N
2285	\N	2Q1D	G307	UMA021	P	TA9	FRIDAY	5	11:20:00	13:00:00	\N
2298	\N	2Q1A	L003	UCS301	P	TBH	THURSDAY	5	11:20:00	13:00:00	\N
2309	\N	2Q1A	B204	UTA016	P	\N	TUESDAY	5	11:20:00	13:00:00	First Week
2263	\N	2 UOQ	ACTIVITY SPACE 2	UTA036	P	VPR	WEDNESDAY	3	09:40:00	11:20:00	First Week
2306	\N	2Q1E	F111	UCS405	T	CHK-RA	TUESDAY	2	08:50:00	09:40:00	\N
2311	\N	2Q1B	G201	UMA021	P	TA12	TUESDAY	5	11:20:00	13:00:00	\N
2312	\N	2Q1C	L207	UCS303	P	JDN	TUESDAY	5	11:20:00	13:00:00	\N
2289	2Q1	\N	LT401	UCS301	L	TBH	MONDAY	6	12:10:00	13:00:00	\N
2296	2Q1	\N	LT401	UTA018	L	SES	MONDAY	11	16:20:00	17:10:00	\N
2236	2C8	\N	LT102	UCS510	L	YAD	TUESDAY	1	08:00:00	08:50:00	\N
2237	2C8	\N	LT102	UCS303	L	GAS	TUESDAY	3	09:40:00	10:30:00	\N
2307	2Q1	\N	LT301	UTA018	L	SES	TUESDAY	3	09:40:00	10:30:00	\N
2239	2C8	\N	LT102	UCS301	L	SIK	TUESDAY	4	10:30:00	11:20:00	\N
2308	2Q1	\N	LT301	UCS303	L	GAS	TUESDAY	4	10:30:00	11:20:00	\N
2244	2C8	\N	F209	UES017	L	KKH	TUESDAY	5	11:20:00	12:10:00	\N
2248	2C8	\N	E205	UCS405	L	SS-1	TUESDAY	8	13:50:00	14:40:00	\N
2249	2C8	\N	E205	UTA018	L	AJD	TUESDAY	9	14:40:00	15:30:00	\N
2258	2C8	\N	LT102	UTA018	L	SRR	WEDNESDAY	2	08:50:00	09:40:00	\N
2265	2C8	\N	E205	UCS301	L	ACTIVITY SPACE 2	WEDNESDAY	3	09:40:00	10:30:00	\N
2266	2C8	\N	E205	UCS303	L	ASN	WEDNESDAY	4	10:30:00	11:20:00	\N
2267	2C8	\N	E205	UMA021	L	KKH	WEDNESDAY	5	11:20:00	12:10:00	\N
2268	2C8	\N	E205	UTA018	L	ACTIVITY SPACE 2	WEDNESDAY	6	12:10:00	13:00:00	\N
2270	2C8	\N	LT102	UCS405	L	AAD	WEDNESDAY	9	14:40:00	15:30:00	\N
2276	2C8	\N	LP101	UHU050	L	PKN	WEDNESDAY	12	17:10:00	18:00:00	\N
2300	2Q1	\N	LT301	UCS301	L	TBH	THURSDAY	8	13:50:00	14:40:00	\N
2301	2Q1	\N	LT301	UMA021	L	BHU	THURSDAY	9	14:40:00	15:30:00	\N
2230	2C8	\N	LT102	UTA018	L	SRR	THURSDAY	10	15:30:00	16:20:00	\N
2302	2Q1	\N	LT301	UCS303	L	GAS	THURSDAY	10	15:30:00	16:20:00	\N
2232	2C8	\N	LT102	UCS303	L	GAS	THURSDAY	11	16:20:00	17:10:00	\N
2303	2Q1	\N	LT301	UCS405	L	JAS	THURSDAY	11	16:20:00	17:10:00	\N
2282	2Q1	\N	LT301	UCS405	L	JAS	FRIDAY	3	09:40:00	10:30:00	\N
2283	2Q1	\N	LT301	UCS303	L	GAS	FRIDAY	4	10:30:00	11:20:00	\N
2245	\N	2 TCD	G307	UMA021	P	AJD	TUESDAY	8	13:50:00	15:30:00	\N
2246	\N	2 UNSW	L201	UCS303	P	RHL	TUESDAY	8	13:50:00	15:30:00	\N
2247	\N	2 UOQ	G307	UMA021	P	AJD	TUESDAY	8	13:50:00	15:30:00	\N
2290	\N	2Q1A	L208	UTA018	P	DEM	MONDAY	8	13:50:00	15:30:00	\N
2264	\N	2 UOQ	ACTIVITY SPACE 2	UTA036	P	SPP	WEDNESDAY	3	09:40:00	11:20:00	Second Week
2297	2Q1	\N	LT101	UTA016	L	\N	MONDAY	12	17:10:00	18:00:00	Second Week
2293	\N	2Q1D	C212	UTA016	P	\N	MONDAY	8	13:50:00	15:30:00	First Week
2310	\N	2Q1A	F314	UTA016	P	APS	TUESDAY	5	11:20:00	13:00:00	Second Week
2250	\N	2 UNSW	L003	UCS301	P	YSH-RA	TUESDAY	10	15:30:00	17:10:00	\N
2251	\N	2C8A	G203	UMA021	P	MH	TUESDAY	10	15:30:00	17:10:00	\N
2252	\N	2Q4B	G204	UMA021	P	TA	TUESDAY	10	15:30:00	17:10:00	\N
2271	\N	2 TCD	L208	UTA018	P	LVD	WEDNESDAY	10	15:30:00	17:10:00	\N
2272	\N	2 UOQ	L208	UTA018	P	LVD	WEDNESDAY	10	15:30:00	17:10:00	\N
2273	\N	2C8A	L004	UCS301	P	MNP	WEDNESDAY	10	15:30:00	17:10:00	\N
2274	\N	2C8B	L005	UCS301	P	GVR	WEDNESDAY	10	15:30:00	17:10:00	\N
2275	\N	2Q4A	L209	UTA018	P	YAD-RA	WEDNESDAY	10	15:30:00	17:10:00	\N
2291	\N	2Q1C	B204	UTA016	P	AMJ	MONDAY	8	13:50:00	15:30:00	First Week
2292	\N	2Q1C	F314	UTA016	P	KL	MONDAY	8	13:50:00	15:30:00	Second Week
2294	\N	2Q1D	F315	UTA016	P	VKS	MONDAY	8	13:50:00	15:30:00	Second Week
2315	\N	2Q1D	F110	UCS405	T	VSL	TUESDAY	6	12:10:00	13:00:00	\N
2316	\N	2Q1B	F111	UCS405	T	CHK-RA	TUESDAY	9	14:40:00	15:30:00	\N
292	\N	1D1A	G325	UPH013	P	\N	THURSDAY	1	08:00:00	09:40:00	\N
293	\N	1D1E	D115	UES101	P	\N	THURSDAY	1	08:00:00	09:40:00	\N
2322	\N	2Q1A	L202	UCS303	P	GAS	WEDNESDAY	3	09:40:00	11:20:00	\N
2323	\N	2Q1B	L005	UCS301	P	TBH	WEDNESDAY	3	09:40:00	11:20:00	\N
2324	\N	2Q1C	G307	UMA021	P	TA6	WEDNESDAY	3	09:40:00	11:20:00	\N
2325	\N	2Q1D	L201	UCS303	P	RHL	WEDNESDAY	3	09:40:00	11:20:00	\N
2326	\N	2Q1E	G309	UMA021	P	TA7	WEDNESDAY	3	09:40:00	11:20:00	\N
2339	\N	2Q2A	L208	UTA018	P	\N	MONDAY	3	09:40:00	11:20:00	\N
2340	\N	2Q2D	L206	UCS303	P	BAN-RA	MONDAY	3	09:40:00	11:20:00	\N
2357	\N	2Q2E	F314	UTA016	P	\N	THURSDAY	3	09:40:00	11:20:00	Second Week
2365	\N	2Q2E	G309	UMA021	P	\N	TUESDAY	3	09:40:00	11:20:00	\N
2313	\N	2Q1E	C212	UTA016	P	\N	TUESDAY	5	11:20:00	13:00:00	First Week
2348	\N	2Q2E	F111	UCS405	T	RVK	MONDAY	10	15:30:00	16:20:00	\N
2356	\N	2Q2E	F314	UTA016	P	AA	THURSDAY	3	09:40:00	11:20:00	First Week
2367	\N	2Q2A	L003	UCS301	P	PKV-CRA	TUESDAY	5	11:20:00	13:00:00	\N
2375	\N	2Q2C	G309	UMA021	P	MH	WEDNESDAY	5	11:20:00	13:00:00	\N
2366	\N	2Q2A	F110	UCS405	T	AAD	TUESDAY	4	10:30:00	11:20:00	\N
2368	\N	2Q2B	F110	UCS405	T	VSL	TUESDAY	7	13:00:00	13:50:00	\N
2369	\N	2Q2C	F111	UCS405	T	AAD	TUESDAY	7	13:00:00	13:50:00	\N
2372	\N	2Q2D	F110	UCS405	T	NAD-RA	TUESDAY	10	15:30:00	16:20:00	\N
2391	\N	2Q3A	G203	UMA021	P	TA31	MONDAY	5	11:20:00	13:00:00	\N
2392	\N	2Q3B	L207	UCS303	P	JHS-RA	MONDAY	5	11:20:00	13:00:00	\N
2393	\N	2Q3C	L004	UCS301	P	AKU	MONDAY	5	11:20:00	13:00:00	\N
2394	\N	2Q3E	L005	UCS301	P	JOT	MONDAY	5	11:20:00	13:00:00	\N
2370	\N	2Q2B	L003	UCS301	P	RAJ	TUESDAY	8	13:50:00	15:30:00	\N
2371	\N	2Q2C	L208	UTA018	P	NEG	TUESDAY	8	13:50:00	15:30:00	\N
2376	\N	2Q2A	L202	UCS303	P	BAN-RA	WEDNESDAY	8	13:50:00	15:30:00	\N
2377	\N	2Q2B	L011	UTA018	P	\N	WEDNESDAY	8	13:50:00	15:30:00	\N
2378	\N	2Q2D	G309	UMA021	P	TA30	WEDNESDAY	8	13:50:00	15:30:00	\N
2390	\N	2Q3A	F111	UCS405	T	NAA	MONDAY	4	10:30:00	11:20:00	\N
2379	\N	2Q2E	L201	UCS303	P	ISR-RA	WEDNESDAY	8	13:50:00	15:30:00	\N
2317	\N	2Q1B	L208	UTA018	P	HSP	TUESDAY	10	15:30:00	17:10:00	\N
2338	2Q2	\N	LT303	UCS301	L	KAP	MONDAY	2	08:50:00	09:40:00	\N
2341	2Q2	\N	LT302	UCS320	L	SAM	MONDAY	7	13:00:00	13:50:00	Alternate Week
2342	2Q2	\N	LT302	UTA018	L	NEG	MONDAY	8	13:50:00	14:40:00	\N
2343	2Q2	\N	LT302	UMA021	L	AJD	MONDAY	9	14:40:00	15:30:00	\N
2395	2Q3	\N	LT301	UCS301	L	JOT	MONDAY	10	15:30:00	16:20:00	\N
2396	2Q3	\N	LT301	UCS303	L	NDH	MONDAY	11	16:20:00	17:10:00	\N
2320	2Q1	\N	LT301	UCS320	L	JPK	WEDNESDAY	1	08:00:00	08:50:00	\N
2373	2Q2	\N	LT401	UCS301	L	KAP	WEDNESDAY	1	08:00:00	08:50:00	\N
2321	2Q1	\N	LT301	UTA018	L	SES	WEDNESDAY	2	08:50:00	09:40:00	\N
2327	2Q1	\N	LT301	UCS405	L	TBH	WEDNESDAY	5	11:20:00	12:10:00	\N
2328	2Q1	\N	LT301	UMA021	L	BHU	WEDNESDAY	6	12:10:00	13:00:00	\N
2380	2Q2	\N	LT402	UMA021	L	AJD	WEDNESDAY	10	15:30:00	16:20:00	\N
2381	2Q2	\N	LT402	UCS303	L	JDN	WEDNESDAY	11	16:20:00	17:10:00	\N
2358	2Q2	\N	LT303	UTA018	L	NEG	THURSDAY	7	13:00:00	13:50:00	\N
2359	2Q2	\N	LT303	UCS405	L	RVK	THURSDAY	8	13:50:00	14:40:00	\N
2360	2Q2	\N	LT303	UCS301	L	KAP	THURSDAY	9	14:40:00	15:30:00	\N
2332	2Q2	\N	LT303	UCS303	L	JDN	FRIDAY	3	09:40:00	10:30:00	\N
2333	2Q2	\N	LT303	UMA021	L	AJD	FRIDAY	4	10:30:00	11:20:00	\N
2334	2Q2	\N	LT303	UTA018	L	NEG	FRIDAY	5	11:20:00	12:10:00	\N
2335	2Q2	\N	LT303	UCS405	L	RVK	FRIDAY	6	12:10:00	13:00:00	\N
2385	2Q3	\N	LT302	UCS303	L	NDH	FRIDAY	8	13:50:00	14:40:00	\N
2386	2Q3	\N	LT302	UMA021	L	MH	FRIDAY	9	14:40:00	15:30:00	\N
2387	2Q3	\N	LT302	UCS301	L	JOT	FRIDAY	10	15:30:00	16:20:00	\N
2388	2Q3	\N	LT302	UTA018	L	LVD	FRIDAY	11	16:20:00	17:10:00	\N
2318	\N	2Q1D	L202	UCS303	P	SHV	TUESDAY	10	15:30:00	17:10:00	\N
2319	\N	2Q1E	L011	UTA018	P	DEM	TUESDAY	10	15:30:00	17:10:00	\N
2329	\N	2Q1E	L207	UCS303	P	HRM-RA	WEDNESDAY	10	15:30:00	17:10:00	\N
2345	\N	2Q2C	F314	UTA016	P	\N	MONDAY	10	15:30:00	17:10:00	Second Week
2336	2Q2	\N	LT102	UTA016	L	\N	FRIDAY	12	17:10:00	18:00:00	Second Week
2347	\N	2Q2D	F315	UTA016	P	\N	MONDAY	10	15:30:00	17:10:00	Second Week
2361	\N	2Q2B	L201	UCS303	P	RHL	THURSDAY	10	15:30:00	17:10:00	\N
2362	\N	2Q2C	L202	UCS303	P	MJU	THURSDAY	10	15:30:00	17:10:00	\N
2363	\N	2Q2D	L004	UCS301	P	RMT	THURSDAY	10	15:30:00	17:10:00	\N
2364	\N	2Q2E	L005	UCS301	P	GVR	THURSDAY	10	15:30:00	17:10:00	\N
2344	\N	2Q2C	F314	UTA016	P	DKJ	MONDAY	10	15:30:00	17:10:00	First Week
2346	\N	2Q2D	F315	UTA016	P	AMG	MONDAY	10	15:30:00	17:10:00	First Week
2314	\N	2Q1E	F315	UTA016	P	NK	TUESDAY	5	11:20:00	13:00:00	Second Week
2433	\N	2F1A	G204	UMA035	P	RJD	FRIDAY	1	08:00:00	09:40:00	\N
2399	\N	2Q3B	L005	UCS301	P	TBH	THURSDAY	3	09:40:00	11:20:00	\N
2400	\N	2Q3C	L207	UCS303	P	JHS-RA	THURSDAY	3	09:40:00	11:20:00	\N
2415	\N	2Q3C	G204	UMA021	P	\N	TUESDAY	5	11:20:00	13:00:00	\N
2416	\N	2Q3D	G203	UMA021	P	\N	TUESDAY	5	11:20:00	13:00:00	\N
2408	\N	2Q3E	F110	UCS405	T	VSL	THURSDAY	10	15:30:00	16:20:00	\N
2429	\N	2Q3D	F315	UTA016	P	PKC	WEDNESDAY	8	13:50:00	15:30:00	First Week
2411	\N	2Q3B	F110	UCS405	T	JAS	TUESDAY	3	09:40:00	10:30:00	\N
2412	\N	2Q3C	F111	UCS405	T	ADT	TUESDAY	3	09:40:00	10:30:00	\N
2424	\N	2Q3B	F315	UTA016	P	\N	WEDNESDAY	5	11:20:00	13:00:00	Second Week
2425	\N	2Q3D	F111	UCS405	T	VSL	WEDNESDAY	7	13:00:00	13:50:00	\N
2436	\N	2F1A	F201	UCS321	P	\N	FRIDAY	5	11:20:00	13:00:00	\N
2437	\N	2F1A	F201	UCS321	P	\N	FRIDAY	6	12:10:00	13:50:00	\N
2426	\N	2Q3A	L207	UCS303	P	ABD	WEDNESDAY	8	13:50:00	15:30:00	\N
2442	2F1	\N	LT101	UTD003	L	\N	MONDAY	5	11:20:00	12:10:00	\N
2443	2F1	\N	\N	VK	L	\N	MONDAY	6	12:10:00	13:00:00	\N
2447	\N	2F1A	F301	UEC612	T	BG	THURSDAY	4	10:30:00	11:20:00	\N
2430	\N	2Q3D	F315	UTA016	P	\N	WEDNESDAY	8	13:50:00	15:30:00	Second Week
2450	\N	2F1A	B209	UEC311	T	ST	THURSDAY	9	14:40:00	15:30:00	\N
2451	\N	2F1C	F301	UES012	T	KUS	THURSDAY	9	14:40:00	15:30:00	\N
2453	\N	2F1C	F301	UEC612	T	MB	THURSDAY	10	15:30:00	16:20:00	\N
2454	\N	2F1C	F301	UEC311	T	ST	THURSDAY	11	16:20:00	17:10:00	\N
2431	\N	2Q3E	L208	UTA018	P	\N	WEDNESDAY	8	13:50:00	15:30:00	\N
2421	\N	2Q3A	F314	UTA016	P	APH	WEDNESDAY	5	11:20:00	13:00:00	First Week
2462	\N	2F1B	F301	UES012	T	\N	TUESDAY	9	14:40:00	15:30:00	\N
2463	\N	2F1B	B107	UEC612	T	MB	TUESDAY	10	15:30:00	16:20:00	\N
2464	\N	2F1B	B107	UEC311	T	ST	TUESDAY	11	16:20:00	17:10:00	\N
2422	\N	2Q3A	B204	UTA016	P	AMJ	WEDNESDAY	5	11:20:00	13:00:00	Second Week
2478	\N	2F2A	C325	UEC612	P	MB	FRIDAY	8	13:50:00	15:30:00	\N
2423	\N	2Q3B	F315	UTA016	P	MDM	WEDNESDAY	5	11:20:00	13:00:00	First Week
2427	\N	2Q3C	F314	UTA016	P	NK	WEDNESDAY	8	13:50:00	15:30:00	First Week
2472	\N	2F1A	F301	UES012	T	\N	WEDNESDAY	10	15:30:00	16:20:00	\N
2405	\N	2Q3A	L003	UCS301	P	GYT-RA	THURSDAY	10	15:30:00	17:10:00	\N
2406	\N	2Q3C	L011	UTA018	P	SBH	THURSDAY	10	15:30:00	17:10:00	\N
2477	\N	2F2A	F301	UES012	T	\N	FRIDAY	5	11:20:00	12:10:00	\N
2441	2F1	\N	F201	UEC311	L	SV	MONDAY	4	10:30:00	11:20:00	\N
2444	2F1	\N	F201	UMA035	L	RJD	MONDAY	9	14:40:00	15:30:00	\N
2460	2F1	\N	F201	UCS321	L	VKM	TUESDAY	5	11:20:00	12:10:00	\N
2468	2F1	\N	F201	UMA035	L	RJD	WEDNESDAY	3	09:40:00	10:30:00	\N
2469	2F1	\N	F201	UEC311	L	SV	WEDNESDAY	4	10:30:00	11:20:00	\N
2470	2F1	\N	F201	UES012	L	KUS	WEDNESDAY	5	11:20:00	12:10:00	\N
2471	2F1	\N	F201	UEC612	L	BG	WEDNESDAY	9	14:40:00	15:30:00	\N
2448	2F1	\N	F202	UMA035	L	RJD	THURSDAY	5	11:20:00	12:10:00	\N
2449	2F1	\N	F202	UES012	L	KUS	THURSDAY	6	12:10:00	13:00:00	\N
2434	2F1	\N	F201	UES012	L	KUS	FRIDAY	3	09:40:00	10:30:00	\N
2475	2F2	\N	F202	UES012	L	OPP	FRIDAY	3	09:40:00	10:30:00	\N
2435	2F1	\N	F201	UEC612	L	BG	FRIDAY	4	10:30:00	11:20:00	\N
2476	2F2	\N	F202	UMA035	L	TV	FRIDAY	4	10:30:00	11:20:00	\N
2409	2Q3	\N	LT303	UTA018	L	LVD	TUESDAY	1	08:00:00	08:50:00	\N
2410	2Q3	\N	LT303	UCS405	L	NNA	TUESDAY	2	08:50:00	09:40:00	\N
2417	2Q3	\N	LT403	UCS405	L	NNA	WEDNESDAY	1	08:00:00	08:50:00	\N
2418	2Q3	\N	LT403	UMA021	L	MH	WEDNESDAY	2	08:50:00	09:40:00	\N
2397	2Q3	\N	LT401	UCS303	L	NDH	THURSDAY	1	08:00:00	08:50:00	\N
2398	2Q3	\N	LT401	UTA018	L	LVD	THURSDAY	2	08:50:00	09:40:00	\N
2402	2Q3	\N	LT302	UCS405	L	NNA	THURSDAY	7	13:00:00	13:50:00	\N
2403	2Q3	\N	LT302	UMA021	L	MH	THURSDAY	8	13:50:00	14:40:00	\N
2404	2Q3	\N	LT302	UCS303	L	JOT	THURSDAY	9	14:40:00	15:30:00	\N
2407	\N	2Q3D	L208	UTA018	P	NEG	THURSDAY	10	15:30:00	17:10:00	\N
2432	\N	2Q3E	G307	UMA021	P	TA22	WEDNESDAY	10	15:30:00	17:10:00	\N
2452	\N	2F1A	C325	UEC612	P	AS	THURSDAY	10	15:30:00	17:10:00	\N
2473	\N	2F1B	C325	UEC612	P	GPK	WEDNESDAY	10	15:30:00	17:10:00	\N
2474	\N	2F1C	G321	UES012	P	\N	WEDNESDAY	10	15:30:00	17:10:00	\N
2481	\N	2F2C	G249	UES012	P	\N	FRIDAY	10	15:30:00	17:10:00	\N
2428	\N	2Q3C	B204	UTA016	P	AMJ	WEDNESDAY	8	13:50:00	15:30:00	Second Week
2465	2F1	\N	LT101	UTA016	L	\N	TUESDAY	12	17:10:00	18:00:00	Second Week
2438	\N	2F1C	B204	UTA016	P	DG	FRIDAY	8	13:50:00	15:30:00	First Week
2439	\N	2F1C	F314	UTA016	P	PKC	FRIDAY	8	13:50:00	15:30:00	Second Week
2479	\N	2F2C	F314	UTA016	P	PKC	FRIDAY	8	13:50:00	15:30:00	First Week
2480	\N	2F2C	B204	UTA016	P	DG	FRIDAY	8	13:50:00	15:30:00	Second Week
2482	\N	2F2B	F301	UES012	T	\N	MONDAY	2	08:50:00	09:40:00	\N
1246	\N	1B5C	D112	UES101	P	SNL	WEDNESDAY	1	08:00:00	09:40:00	\N
2503	2F2	\N	LT102	UTA016	L	\N	TUESDAY	12	17:10:00	18:00:00	Second Week
2487	\N	2F2A	B107	UEC311	T	SV	MONDAY	10	15:30:00	16:20:00	\N
2489	\N	2F2A	B107	UEC612	T	AS	MONDAY	11	16:20:00	17:10:00	\N
2491	\N	2F2A	G203	UMA035	P	TV	THURSDAY	5	11:20:00	13:00:00	\N
2492	\N	2F2C	C325	UEC612	P	\N	THURSDAY	5	11:20:00	13:00:00	\N
2540	\N	2F3B	C325	UEC612	P	\N	TUESDAY	5	11:20:00	13:00:00	\N
2549	\N	2F3B	G204	UMA035	P	TV	WEDNESDAY	5	11:20:00	13:00:00	\N
2550	\N	2F3C	G321	UES012	P	\N	WEDNESDAY	5	11:20:00	13:00:00	\N
2504	\N	2F2C	F301	UES012	T	\N	WEDNESDAY	2	08:50:00	09:40:00	\N
2485	\N	2F2B	C325	UEC612	P	AS	MONDAY	8	13:50:00	15:30:00	\N
2486	\N	2F2C	G201	UMA035	P	TA19	MONDAY	8	13:50:00	15:30:00	\N
2509	\N	2F2B	G203	UMA035	P	RJD	WEDNESDAY	8	13:50:00	15:30:00	\N
2534	\N	2F3C	C325	UEC612	P	BG	THURSDAY	8	13:50:00	15:30:00	\N
2510	\N	2F2C	F301	UEC311	T	SP	WEDNESDAY	8	13:50:00	14:40:00	\N
2511	\N	2F2C	F301	UEC612	T	AS	WEDNESDAY	9	14:40:00	15:30:00	\N
2513	\N	2F2B	B107	UEC311	T	SV	WEDNESDAY	10	15:30:00	16:20:00	\N
2514	\N	2F2B	B107	UEC612	T	MB	WEDNESDAY	11	16:20:00	17:10:00	\N
2551	\N	2F3A	G204	UMA035	P	TV	WEDNESDAY	8	13:50:00	15:30:00	\N
2516	\N	2F3C	F301	UEC311	T	SP	FRIDAY	3	09:40:00	10:30:00	\N
2517	\N	2F3C	F301	UEC612	T	\N	FRIDAY	4	10:30:00	11:20:00	\N
2545	2F3	\N	LT101	UTA016	L	\N	TUESDAY	12	17:10:00	18:00:00	Second Week
2520	\N	2F3B	F301	UEC612	T	BG	FRIDAY	9	14:40:00	15:30:00	\N
2521	\N	2F3B	F301	UEC311	T	SP	FRIDAY	10	15:30:00	16:20:00	\N
2528	\N	2F3B	F301	UES012	T	\N	MONDAY	10	15:30:00	16:20:00	\N
2488	\N	2F2B	G321	UES012	P	\N	MONDAY	10	15:30:00	17:10:00	\N
2495	\N	2F2A	F201	UCS321	P	\N	THURSDAY	10	15:30:00	17:10:00	\N
2512	\N	2F2A	G249	UES012	P	\N	WEDNESDAY	10	15:30:00	17:10:00	\N
2527	\N	2F3A	C325	UEC612	P	MB	MONDAY	10	15:30:00	17:10:00	\N
2536	\N	2F3C	F301	UES012	T	\N	TUESDAY	2	08:50:00	09:40:00	\N
2529	\N	2F3C	G203	UMA035	P	TA40	MONDAY	10	15:30:00	17:10:00	\N
2535	\N	2F3A	F202	UCS321	P	ARN	THURSDAY	10	15:30:00	17:10:00	\N
2539	\N	2F3A	F301	UEC311	T	SP	TUESDAY	5	11:20:00	12:10:00	\N
2544	\N	2F3B	G249	UES012	P	KUS	TUESDAY	10	15:30:00	17:10:00	\N
2496	\N	2F2A	F201	UCS321	P	\N	THURSDAY	11	16:20:00	18:00:00	\N
2543	\N	2F3A	F301	UES012	T	OPP	TUESDAY	10	15:30:00	16:20:00	\N
2548	\N	2F3A	F301	UEC612	T	AS	WEDNESDAY	5	11:20:00	12:10:00	\N
2564	\N	2S1E	B216	UTA030	P	RJS	MONDAY	8	13:50:00	15:30:00	First Week
2565	\N	2S1E	L101	UTA030	P	KAS	MONDAY	8	13:50:00	15:30:00	Second Week
2497	\N	2F2A	F314	UTA016	P	PKC	TUESDAY	3	09:40:00	11:20:00	First Week
2558	2S1	\N	B301	UES301	L	\N	FRIDAY	6	12:10:00	13:00:00	\N
2563	2S1	\N	B301	UES301	L	\N	MONDAY	6	12:10:00	13:00:00	\N
2566	\N	2S1A	E308	UMA301	T	MDL	MONDAY	9	14:40:00	15:30:00	\N
2567	\N	2S1B	E302	ULC302	T	NIN	MONDAY	9	14:40:00	15:30:00	\N
2483	2F2	\N	F202	UES012	L	OPP	MONDAY	3	09:40:00	10:30:00	\N
2561	2S1	\N	B301	ULC303	L	ALK	MONDAY	4	10:30:00	11:20:00	\N
2484	2F2	\N	F202	UEC612	L	MB	MONDAY	4	10:30:00	11:20:00	\N
2562	2S1	\N	B301	ULC301	L	ADG	MONDAY	5	11:20:00	12:10:00	\N
2537	2F3	\N	F201	UEC311	L	SP	TUESDAY	3	09:40:00	10:30:00	\N
2538	2F3	\N	F201	UEC612	L	AS	TUESDAY	4	10:30:00	11:20:00	\N
2501	2F2	\N	F202	UEC612	L	MB	TUESDAY	5	11:20:00	12:10:00	\N
2502	2F2	\N	F202	UEC311	L	ST	TUESDAY	6	12:10:00	13:00:00	\N
2541	2F3	\N	F201	UES012	L	JTK	TUESDAY	8	13:50:00	14:40:00	\N
2542	2F3	\N	F201	UMA035	L	FM	TUESDAY	9	14:40:00	15:30:00	\N
2505	2F2	\N	F202	UMA035	L	TV	WEDNESDAY	3	09:40:00	10:30:00	\N
2506	2F2	\N	F202	UEC311	L	ST	WEDNESDAY	4	10:30:00	11:20:00	\N
2508	2F2	\N	F202	UCS321	L	VKM	WEDNESDAY	6	12:10:00	13:00:00	\N
2552	2F3	\N	F201	UCS321	L	ARN	WEDNESDAY	10	15:30:00	16:20:00	\N
2553	2F3	\N	F201	UCS321	L	ARN	WEDNESDAY	11	16:20:00	17:10:00	\N
2530	2F3	\N	F201	UMA035	L	FM	THURSDAY	3	09:40:00	10:30:00	\N
2490	2F2	\N	F202	UEC612	L	MB	THURSDAY	4	10:30:00	11:20:00	\N
2531	2F3	\N	F201	UEC612	L	AS	THURSDAY	4	10:30:00	11:20:00	\N
2532	2F3	\N	F201	UEC311	L	SP	THURSDAY	5	11:20:00	12:10:00	\N
2533	2F3	\N	F201	UES012	L	JTK	THURSDAY	6	12:10:00	13:00:00	\N
2493	2F2	\N	F201	UMA035	L	TV	THURSDAY	8	13:50:00	14:40:00	\N
2494	2F2	\N	F201	UES012	L	OPP	THURSDAY	9	14:40:00	15:30:00	\N
2554	2S1	\N	B301	ULC301	L	ADG	FRIDAY	2	08:50:00	09:40:00	\N
2515	2F3	\N	F202	UMA035	L	FM	FRIDAY	2	08:50:00	09:40:00	\N
2557	2S1	\N	B301	ULC302	L	NIN	FRIDAY	5	11:20:00	12:10:00	\N
2518	2F3	\N	F202	UES012	L	JTK	FRIDAY	5	11:20:00	12:10:00	\N
2519	2F3	\N	F202	UEC612	L	AS	FRIDAY	6	12:10:00	13:00:00	\N
2574	\N	2S1E	E308	UMA301	T	MDL	MONDAY	10	15:30:00	16:20:00	\N
2575	\N	2S1E	E308	ULC302	T	NIN	MONDAY	11	16:20:00	17:10:00	\N
360	\N	1A1C	H221	UES013	P	\N	THURSDAY	1	08:00:00	09:40:00	Second Week
2578	2S1	\N	\N	KKG	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
2622	\N	2E1D	B211	UEI301	P	TA9	THURSDAY	2	08:50:00	10:30:00	\N
2582	\N	2S1A	B301	ULC302	T	NIN	TUESDAY	2	08:50:00	09:40:00	\N
2583	\N	2S1B	E301	UMA301	T	MDL	TUESDAY	2	08:50:00	09:40:00	\N
2584	2S1	\N	B301	UCS321	L	\N	TUESDAY	3	09:40:00	10:30:00	\N
2585	2S1	\N	\N	KKG	L	\N	TUESDAY	4	10:30:00	11:20:00	\N
2586	2S1	\N	LT101	UTD003	L	\N	TUESDAY	5	11:20:00	12:10:00	\N
2587	2S1	\N	\N	SSS	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
2635	\N	2E1A	D206B	UES034	P	GK	TUESDAY	3	09:40:00	11:20:00	\N
2636	\N	2E1B	B211	UEI408	P	VS	TUESDAY	3	09:40:00	11:20:00	\N
2577	\N	2S1A	B301	UCS321	P	\N	THURSDAY	4	10:30:00	12:10:00	\N
2625	\N	2E1A	B211	UEI301	P	SGK	THURSDAY	4	10:30:00	12:10:00	\N
2627	\N	2E1D	L101	UTA030	P	AKV	THURSDAY	5	11:20:00	13:00:00	Second Week
2593	2S1	\N	B301	UTA030	L	\N	WEDNESDAY	6	12:10:00	13:00:00	\N
2601	\N	2S1C	E305	UMA301	T	MDL	WEDNESDAY	10	15:30:00	16:20:00	\N
2602	\N	2S1D	E302	ULC302	T	NIN	WEDNESDAY	10	15:30:00	16:20:00	\N
2603	\N	2S1C	E314	ULC302	T	NIN	WEDNESDAY	11	16:20:00	17:10:00	\N
2604	\N	2S1D	E305	UMA301	T	MDL	WEDNESDAY	11	16:20:00	17:10:00	\N
2607	2E1	\N	B301	UCS321	L	\N	FRIDAY	3	09:40:00	10:30:00	\N
2608	2E1	\N	\N	KKG	L	\N	FRIDAY	4	10:30:00	11:20:00	\N
2595	\N	2S1C	L101	UTA030	P	SAS-RA	WEDNESDAY	8	13:50:00	15:30:00	Second Week
2616	2E1	\N	\N	KKG	L	\N	MONDAY	9	14:40:00	15:30:00	\N
2617	\N	2E1A	E302	UEI408	T	VS	MONDAY	10	15:30:00	16:20:00	\N
2618	\N	2E1B	E301	UEI301	T	SGK	MONDAY	10	15:30:00	16:20:00	\N
2621	\N	2E1B	E302	UEI408	T	VS	MONDAY	11	16:20:00	17:10:00	\N
2623	\N	2E1A	E306	UMA302	T	RCH	THURSDAY	3	09:40:00	10:30:00	\N
2624	\N	2E1C	E308	UEI301	T	SGK	THURSDAY	3	09:40:00	10:30:00	\N
2629	\N	2E1C	E302	UEI408	T	VS	THURSDAY	8	13:50:00	14:40:00	\N
2630	\N	2E1D	E302	UEI301	T	TA10	THURSDAY	9	14:40:00	15:30:00	\N
2633	\N	2E1B	E303	UMA032	T	RCH	THURSDAY	10	15:30:00	16:20:00	\N
2634	\N	2E1B	E303	UES034	T	TA5	THURSDAY	11	16:20:00	17:10:00	\N
2637	\N	2E1D	E306	UES034	T	TA5	TUESDAY	3	09:40:00	10:30:00	\N
2638	\N	2E1C	E306	UES034	T	TA5	TUESDAY	4	10:30:00	11:20:00	\N
2639	\N	2E1D	E308	UMA032	T	RCH	TUESDAY	4	10:30:00	11:20:00	\N
2640	2E1	\N	LT101	UTD003	L	\N	TUESDAY	5	11:20:00	12:10:00	\N
2641	2E1	\N	\N	SSS	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
2642	2E1	\N	D116	UTA030	L	\N	TUESDAY	8	13:50:00	14:40:00	\N
2598	\N	2S1E	B211	UES301	P	\N	WEDNESDAY	8	13:50:00	15:30:00	\N
2596	\N	2S1D	L101	UTA030	P	SAS-RA	WEDNESDAY	8	13:50:00	15:30:00	First Week
2597	\N	2S1D	B216	UTA030	P	GDS	WEDNESDAY	8	13:50:00	15:30:00	Second Week
2648	\N	2E1A	E308	UES034	T	TA5	WEDNESDAY	2	08:50:00	09:40:00	\N
2649	\N	2E1D	E302	UEI408	T	TA2	WEDNESDAY	2	08:50:00	09:40:00	\N
2626	\N	2E1D	B216	UTA030	P	GDS	THURSDAY	5	11:20:00	13:00:00	First Week
2572	\N	2S1C	H220	ULC301	P	ALK	MONDAY	10	15:30:00	17:10:00	\N
2612	2E1	\N	D116	UES034	L	MDS	MONDAY	3	09:40:00	10:30:00	\N
2613	2E1	\N	D116	UEI301	L	SGK	MONDAY	4	10:30:00	11:20:00	\N
2614	2E1	\N	D116	UEI408	L	VS	MONDAY	5	11:20:00	12:10:00	\N
2643	2E1	\N	D116	UEI301	L	SGK	TUESDAY	9	14:40:00	15:30:00	\N
2588	2S1	\N	B301	UMA301	L	MDL	TUESDAY	9	14:40:00	15:30:00	\N
2644	2E1	\N	D116	UES034	L	MDS	TUESDAY	10	15:30:00	16:20:00	\N
2645	2E1	\N	D116	UMA302	L	RCH	TUESDAY	11	16:20:00	17:10:00	\N
2589	2S1	\N	B301	UMA301	L	MDL	WEDNESDAY	2	08:50:00	09:40:00	\N
2650	2E1	\N	D116	UES034	L	MDS	WEDNESDAY	3	09:40:00	10:30:00	\N
2590	2S1	\N	B301	ULC302	L	NIN	WEDNESDAY	3	09:40:00	10:30:00	\N
2651	2E1	\N	D116	UEI301	L	SGK	WEDNESDAY	4	10:30:00	11:20:00	\N
2591	2S1	\N	B301	ULC303	L	ALK	WEDNESDAY	4	10:30:00	11:20:00	\N
2652	2E1	\N	D116	UMA302	L	RCH	WEDNESDAY	5	11:20:00	12:10:00	\N
2576	2S1	\N	B301	ULC302	L	NIN	THURSDAY	3	09:40:00	10:30:00	\N
2579	2S1	\N	B301	ULC303	L	ALK	THURSDAY	6	12:10:00	13:00:00	\N
2609	2E1	\N	D116	UEI408	L	VS	FRIDAY	5	11:20:00	12:10:00	\N
2573	\N	2S1D	H223	ULC301	P	TA12	MONDAY	10	15:30:00	17:10:00	\N
2580	\N	2S1D	B211	UES301	P	\N	THURSDAY	10	15:30:00	17:10:00	\N
2599	\N	2S1A	H220	ULC301	P	ALK	WEDNESDAY	10	15:30:00	17:10:00	\N
2568	\N	2S1A	B216	UTA030	P	AMK1	MONDAY	10	15:30:00	17:10:00	First Week
2569	\N	2S1A	L101	UTA030	P	ASM	MONDAY	10	15:30:00	17:10:00	Second Week
2570	\N	2S1B	L101	UTA030	P	ASM	MONDAY	10	15:30:00	17:10:00	First Week
2571	\N	2S1B	B216	UTA030	P	AMK1	MONDAY	10	15:30:00	17:10:00	Second Week
2594	\N	2S1C	B216	UTA030	P	GDS	WEDNESDAY	8	13:50:00	15:30:00	First Week
2654	\N	2E1A	E308	UEI301	T	SGK	WEDNESDAY	9	14:40:00	15:30:00	\N
2656	\N	2E1C	E303	UMA032	T	RCH	WEDNESDAY	9	14:40:00	15:30:00	\N
2660	\N	2D1D	E308	UEE301	T	TA3	FRIDAY	2	08:50:00	09:40:00	\N
2661	\N	2D1A	C217	UES302	P	TA7	FRIDAY	3	09:40:00	11:20:00	\N
2665	2D1	\N	D116	UTA030	L	\N	MONDAY	7	13:00:00	13:50:00	\N
2662	\N	2D1D	C117	UEE301	P	SP	FRIDAY	3	09:40:00	11:20:00	\N
2693	\N	2D1A	C117	UEE301	P	TA3	WEDNESDAY	3	09:40:00	11:20:00	\N
2677	\N	2D1C	C217	UES302	P	MIS	THURSDAY	5	11:20:00	13:00:00	\N
2679	\N	2D1D	B216	UTA030	P	GDS	THURSDAY	5	11:20:00	13:00:00	Second Week
2675	\N	2D1C	D116	UEE301	T	TA3	THURSDAY	4	10:30:00	11:20:00	\N
2676	\N	2D1B	D116	UEE301	T	SP	THURSDAY	5	11:20:00	12:10:00	\N
2680	\N	2D1B	D116	UEE307	T	PN	THURSDAY	6	12:10:00	13:00:00	\N
2681	\N	2D1C	E308	UEE307	T	PN	THURSDAY	9	14:40:00	15:30:00	\N
2708	\N	2O1A	C328	UNC401	P	AKA	FRIDAY	5	11:20:00	13:00:00	\N
2709	\N	2O1B	C332	UNC501	P	DGS	FRIDAY	5	11:20:00	13:00:00	\N
2710	\N	2O1C	C327	UNC302	P	CDM	FRIDAY	5	11:20:00	13:00:00	\N
2689	2D1	\N	LT101	UTD003	L	\N	TUESDAY	5	11:20:00	12:10:00	\N
2690	2D1	\N	\N	SSS	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
2711	\N	2O1D	C334	UEC304	P	MKR	FRIDAY	5	11:20:00	13:00:00	\N
2696	2D1	\N	D116	UCS321	L	\N	WEDNESDAY	8	13:50:00	14:40:00	\N
2697	2D1	\N	\N	KKG	L	\N	WEDNESDAY	9	14:40:00	15:30:00	\N
2698	\N	2D1A	E308	UEE307	T	PN	WEDNESDAY	10	15:30:00	16:20:00	\N
2702	\N	2D1A	E301	UEE301	T	SP	WEDNESDAY	11	16:20:00	17:10:00	\N
2703	\N	2D1D	E308	UEC307	T	PN	WEDNESDAY	11	16:20:00	17:10:00	\N
2705	\N	2O1C	B107	UEC304	T	\N	FRIDAY	2	08:50:00	09:40:00	\N
2663	\N	2D1A	D116	UCS321	P	KKG	FRIDAY	8	13:50:00	15:30:00	\N
2666	\N	2D1A	G204	UMA028	P	RA8	MONDAY	8	13:50:00	15:30:00	\N
2667	\N	2D1B	C117	UEE301	P	TA3	MONDAY	8	13:50:00	15:30:00	\N
2668	\N	2D1C	G307	UMA028	P	ANK	MONDAY	8	13:50:00	15:30:00	\N
2669	\N	2D1D	G309	UMA028	P	TA1	MONDAY	8	13:50:00	15:30:00	\N
2728	\N	2O1E	C334	UEC304	P	\N	THURSDAY	8	13:50:00	15:30:00	\N
2655	\N	2E1B	D206B	UES034	P	TA5	WEDNESDAY	9	14:40:00	16:20:00	\N
2717	\N	2O1A	F301	UEC304	T	\N	MONDAY	5	11:20:00	12:10:00	\N
2718	\N	2O1B	B107	UNC305	T	ST	MONDAY	5	11:20:00	12:10:00	\N
2657	\N	2E1A	B211	UEI408	P	VS	WEDNESDAY	10	15:30:00	17:10:00	\N
2682	\N	2D1A	L101	UTA030	P	AKV	THURSDAY	10	15:30:00	17:10:00	First Week
2683	\N	2D1A	B216	UTA030	P	AMK-1	THURSDAY	10	15:30:00	17:10:00	Second Week
2729	\N	2O1A	B107	UNC305	T	PK	THURSDAY	9	14:40:00	15:30:00	\N
2733	2O1	\N	LT101	UTD003	L	\N	TUESDAY	1	08:00:00	08:50:00	\N
2734	2O1	\N	\N	VK	L	\N	TUESDAY	2	08:50:00	09:40:00	\N
2715	2O1	\N	B304	UNC401	L	AKA	MONDAY	3	09:40:00	10:30:00	\N
2716	2O1	\N	B304	UEC304	L	MKR	MONDAY	4	10:30:00	11:20:00	\N
2719	2O1	\N	B304	UNC305	L	ST	MONDAY	8	13:50:00	14:40:00	\N
2720	2O1	\N	B304	UNC302	L	CDM	MONDAY	9	14:40:00	15:30:00	\N
2670	2D1	\N	D116	UEE301	L	SP	MONDAY	10	15:30:00	16:20:00	\N
2671	2D1	\N	D116	UES302	L	MIS	MONDAY	11	16:20:00	17:10:00	\N
2686	2D1	\N	D116	UEE301	L	SP	TUESDAY	2	08:50:00	09:40:00	\N
2687	2D1	\N	D116	UEE307	L	PN	TUESDAY	3	09:40:00	10:30:00	\N
2688	2D1	\N	D116	UES302	L	MIS	TUESDAY	4	10:30:00	11:20:00	\N
2695	2D1	\N	D115	UMA028	L	ANK	WEDNESDAY	5	11:20:00	12:10:00	\N
2672	2D1	\N	D116	UMA028	L	ANK	THURSDAY	1	08:00:00	08:50:00	\N
2673	2D1	\N	D116	UEE301	L	SP	THURSDAY	2	08:50:00	09:40:00	\N
2674	2D1	\N	D116	UEE307	L	PN	THURSDAY	3	09:40:00	10:30:00	\N
2726	2O1	\N	B304	UNC501	L	DGS	THURSDAY	5	11:20:00	12:10:00	\N
2727	2O1	\N	B304	UEC304	L	MKR	THURSDAY	6	12:10:00	13:00:00	\N
2706	2O1	\N	B304	UNC305	L	ST	FRIDAY	3	09:40:00	10:30:00	\N
2707	2O1	\N	B304	UCS321	L	SMV	FRIDAY	4	10:30:00	11:20:00	\N
2712	2O1	\N	B304	UNC401	L	AKA	FRIDAY	9	14:40:00	15:30:00	\N
2664	2D1	\N	D115	UMA028	L	ANK	FRIDAY	10	15:30:00	16:20:00	\N
2713	2O1	\N	B304	UNC302	L	CDM	FRIDAY	10	15:30:00	16:20:00	\N
2684	\N	2D1C	C117	UEE301	P	TA3	THURSDAY	10	15:30:00	17:10:00	\N
2685	\N	2D1D	C217	UES302	P	MIS	THURSDAY	10	15:30:00	17:10:00	\N
2699	\N	2D1B	G201	UMA028	P	RA8	WEDNESDAY	10	15:30:00	17:10:00	\N
361	\N	1A1D	H222	UES013	P	TA14	THURSDAY	1	08:00:00	09:40:00	First Week
2658	\N	2E1C	B216	UTA030	P	AM	WEDNESDAY	10	15:30:00	17:10:00	First Week
2659	\N	2E1C	L101	UTA030	P	KAS	WEDNESDAY	10	15:30:00	17:10:00	Second Week
2700	\N	2D1C	L101	UTA030	P	KAS	WEDNESDAY	10	15:30:00	17:10:00	First Week
2701	\N	2D1C	B216	UTA030	P	AM	WEDNESDAY	10	15:30:00	17:10:00	Second Week
2678	\N	2D1D	L101	UTA030	P	AKV	THURSDAY	5	11:20:00	13:00:00	First Week
2739	\N	2O1E	F301	UEC304	T	\N	TUESDAY	3	09:40:00	10:30:00	\N
2740	\N	2O1E	F301	UNC305	T	PK	TUESDAY	4	10:30:00	11:20:00	\N
362	\N	1A1D	H222	UES013	P	\N	THURSDAY	1	08:00:00	09:40:00	Second Week
2754	\N	2O2A	C332	UNC501	P	SUK	FRIDAY	3	09:40:00	11:20:00	\N
2744	\N	2O1D	B107	UNC305	T	NS	TUESDAY	9	14:40:00	15:30:00	\N
2764	\N	2O2A	C334	UEC304	P	ARP	MONDAY	3	09:40:00	11:20:00	\N
2765	\N	2O2B	C327	UNC302	P	TSP	MONDAY	3	09:40:00	11:20:00	\N
2748	\N	2O1B	B107	UEC304	T	\N	WEDNESDAY	5	11:20:00	12:10:00	\N
2749	\N	2O1C	B107	UNC305	T	NS	WEDNESDAY	7	13:00:00	13:50:00	\N
2750	\N	2O1D	F301	UEC304	T	ARP	WEDNESDAY	7	13:00:00	13:50:00	\N
2779	\N	2O2B	C326	UNC401	P	\N	THURSDAY	5	11:20:00	13:00:00	\N
2781	\N	2O2D	C328	UNC401	P	SMD	THURSDAY	5	11:20:00	13:00:00	\N
2788	\N	2O2B	C334	UEC304	P	\N	TUESDAY	5	11:20:00	13:00:00	\N
2789	\N	2O2C	C332	UNC501	P	KUA-RA	TUESDAY	5	11:20:00	13:00:00	\N
2757	\N	2O2B	B107	UNC305	T	\N	FRIDAY	8	13:50:00	14:40:00	\N
2758	\N	2O2C	F301	UEC304	T	ARP	FRIDAY	8	13:50:00	14:40:00	\N
2790	\N	2O2D	C327	UNC302	P	CDM	TUESDAY	5	11:20:00	13:00:00	\N
2760	\N	2O2A	B107	UNC305	T	\N	FRIDAY	10	15:30:00	16:20:00	\N
2761	\N	2O2D	F310	UEC304	T	ARP	FRIDAY	10	15:30:00	16:20:00	\N
2768	\N	2O2E	B107	UNC305	T	\N	MONDAY	4	10:30:00	11:20:00	\N
2820	\N	2O3B	C327	UNC302	P	CDM	THURSDAY	5	11:20:00	13:00:00	\N
2821	\N	2O3C	C332	UNC501	P	KUA-RA	THURSDAY	5	11:20:00	13:00:00	\N
2771	\N	2O2B	B107	UEC304	T	MKA	MONDAY	9	14:40:00	15:30:00	\N
2772	\N	2O2D	F301	UNC305	T	PK	MONDAY	9	14:40:00	15:30:00	\N
2743	\N	2O1E	C211	UNC401	P	PV	TUESDAY	8	13:50:00	15:30:00	\N
2807	\N	2O3A	C332	UNC501	P	MJS	FRIDAY	8	13:50:00	15:30:00	\N
2780	\N	2O2C	F301	UNC305	T	ST	THURSDAY	5	11:20:00	12:10:00	\N
2808	\N	2O3D	C328	UNC401	P	\N	FRIDAY	8	13:50:00	15:30:00	\N
2745	\N	2O1D	C332	UNC501	P	KUA-RA	TUESDAY	10	15:30:00	17:10:00	\N
2753	\N	2O1E	C332	UNC501	P	SUK	WEDNESDAY	10	15:30:00	17:10:00	\N
2762	\N	2O2E	C328	UNC401	P	\N	FRIDAY	10	15:30:00	17:10:00	\N
2787	\N	2O2A	B107	UEC304	T	\N	TUESDAY	5	11:20:00	12:10:00	\N
2773	\N	2O2A	C328	UNC401	P	\N	MONDAY	10	15:30:00	17:10:00	\N
2774	\N	2O2B	C332	UNC501	P	\N	MONDAY	10	15:30:00	17:10:00	\N
2775	\N	2O2C	C327	UNC302	P	ANS	MONDAY	10	15:30:00	17:10:00	\N
2776	\N	2O2D	C334	UEC304	P	AKC	MONDAY	10	15:30:00	17:10:00	\N
2799	\N	2O2E	F202	UEC304	T	AKC	WEDNESDAY	9	14:40:00	15:30:00	\N
2784	\N	2O2E	C332	UNC501	P	KUA-RA	THURSDAY	10	15:30:00	17:10:00	\N
2802	\N	2O3B	B107	UNC305	T	NS	FRIDAY	3	09:40:00	10:30:00	\N
2804	\N	2O3B	B107	UEC304	T	\N	FRIDAY	4	10:30:00	11:20:00	\N
2815	2O3	\N	B305	UNC302	L	\N	MONDAY	11	16:20:00	17:10:00	\N
2819	\N	2O3A	B107	UEC304	T	\N	THURSDAY	5	11:20:00	12:10:00	\N
2823	\N	2O3A	B107	UNC305	T	\N	THURSDAY	6	12:10:00	13:00:00	\N
2824	2O3	\N	B305	UNC302	L	\N	THURSDAY	8	13:50:00	14:40:00	\N
2769	2O2	\N	B304	UNC401	L	PV	MONDAY	5	11:20:00	12:10:00	\N
2812	2O3	\N	B305	UNC305	L	PK	MONDAY	5	11:20:00	12:10:00	\N
2770	2O2	\N	B304	UNC305	L	NS	MONDAY	6	12:10:00	13:00:00	\N
2813	2O3	\N	B305	UNC401	L	ANS	MONDAY	6	12:10:00	13:00:00	\N
2814	2O3	\N	B305	UEC304	L	ARP	MONDAY	10	15:30:00	16:20:00	\N
2785	2O2	\N	B304	UNC401	L	PV	TUESDAY	3	09:40:00	10:30:00	\N
2786	2O2	\N	B304	UEC304	L	AKC	TUESDAY	4	10:30:00	11:20:00	\N
2741	2O1	\N	B304	UNC401	L	AKA	TUESDAY	5	11:20:00	12:10:00	\N
2742	2O1	\N	B304	UNC501	L	DGS	TUESDAY	6	12:10:00	13:00:00	\N
2791	2O2	\N	B304	UCS321	L	SMV	TUESDAY	8	13:50:00	14:40:00	\N
2792	2O2	\N	B304	UNC501	L	SUK	TUESDAY	9	14:40:00	15:30:00	\N
2746	2O1	\N	B304	UNC302	L	CDM	WEDNESDAY	3	09:40:00	10:30:00	\N
2747	2O1	\N	B304	UEC304	L	MKR	WEDNESDAY	4	10:30:00	11:20:00	\N
2797	2O2	\N	B304	UEC304	L	AKC	WEDNESDAY	5	11:20:00	12:10:00	\N
2798	2O2	\N	B304	UNC501	L	SUK	WEDNESDAY	6	12:10:00	13:00:00	\N
2751	2O1	\N	B304	UNC305	L	ST	WEDNESDAY	8	13:50:00	14:40:00	\N
2752	2O1	\N	B304	UCS321	L	SMV	WEDNESDAY	9	14:40:00	15:30:00	\N
2800	2O2	\N	B304	UNC401	L	PV	WEDNESDAY	10	15:30:00	16:20:00	\N
2801	2O2	\N	B304	UNC302	L	ANS	WEDNESDAY	11	16:20:00	17:10:00	\N
2777	2O2	\N	B304	UNC302	L	ANS	THURSDAY	3	09:40:00	10:30:00	\N
2817	2O3	\N	B305	UEC304	L	ARP	THURSDAY	3	09:40:00	10:30:00	\N
2818	2O3	\N	B305	UCS321	L	RHL	THURSDAY	4	10:30:00	11:20:00	\N
2782	2O2	\N	B304	UNC501	L	SUK	THURSDAY	8	13:50:00	14:40:00	\N
2783	2O2	\N	B304	UNC305	L	NS	THURSDAY	9	14:40:00	15:30:00	\N
2825	2O3	\N	B305	UNC501	L	MJS	THURSDAY	9	14:40:00	15:30:00	\N
2755	2O2	\N	B304	UNC305	L	NS	FRIDAY	5	11:20:00	12:10:00	\N
2805	2O3	\N	B302	UNC305	L	PK	FRIDAY	5	11:20:00	12:10:00	\N
2756	2O2	\N	B304	UEC304	L	AKC	FRIDAY	6	12:10:00	13:00:00	\N
2806	2O3	\N	B302	UNC401	L	ANS	FRIDAY	6	12:10:00	13:00:00	\N
2759	2O2	\N	B305	UNC302	L	ANS	FRIDAY	9	14:40:00	15:30:00	\N
412	\N	1A2A	G114	UCB009	P	TA20	MONDAY	1	08:00:00	09:40:00	\N
2828	2O3	\N	B305	UNC302	L	\N	TUESDAY	4	10:30:00	11:20:00	\N
2831	\N	2O3A	C328	UNC401	P	AKA	WEDNESDAY	3	09:40:00	11:20:00	\N
2832	\N	2O3B	C334	UEC304	P	ARP	WEDNESDAY	3	09:40:00	11:20:00	\N
2833	\N	2O3C	B107	UNC305	T	NS	WEDNESDAY	3	09:40:00	10:30:00	\N
2834	\N	2O3D	F301	UEC304	T	\N	WEDNESDAY	3	09:40:00	10:30:00	\N
2835	\N	2O3C	B107	UEC304	T	\N	WEDNESDAY	4	10:30:00	11:20:00	\N
2836	\N	2O3D	F301	UNC305	T	PK	WEDNESDAY	4	10:30:00	11:20:00	\N
2887	2V1	\N	LT102	UTA016	L	\N	TUESDAY	12	17:10:00	18:00:00	Second Week
2896	\N	2I1A	G303	UMA034	P	JPR	FRIDAY	5	11:20:00	13:00:00	\N
2844	\N	2V1D	F301	UES012	T	JTK	FRIDAY	2	08:50:00	09:40:00	\N
2897	\N	2I1B	G204	UMA034	P	NK	FRIDAY	5	11:20:00	13:00:00	\N
2898	\N	2I1C	L209	UTA018	P	MAL-RA	FRIDAY	5	11:20:00	13:00:00	\N
2908	\N	2I1C	G307	UMA034	P	TA18	MONDAY	5	11:20:00	13:00:00	\N
2839	\N	2O3A	C334	UEC304	P	\N	WEDNESDAY	8	13:50:00	15:30:00	\N
2850	\N	2V1C	B107	UVD301	T	MKA	FRIDAY	9	14:40:00	15:30:00	\N
2859	\N	2V1D	F301	UEC612	T	GPK	MONDAY	3	09:40:00	10:30:00	\N
2860	\N	2V1D	F301	UVD301	T	\N	MONDAY	4	10:30:00	11:20:00	\N
2840	\N	2O3D	C332	UNC501	P	ABH-RA	WEDNESDAY	8	13:50:00	15:30:00	\N
2862	\N	2V1B	F301	UEC612	T	\N	MONDAY	6	12:10:00	13:00:00	\N
2864	2V1	\N	LT101	UTD003	L	\N	MONDAY	10	15:30:00	16:20:00	\N
2865	2V1	\N	\N	VK	L	\N	MONDAY	11	16:20:00	17:10:00	\N
2849	\N	2V1A	G203	UMA035	P	TA15	FRIDAY	8	13:50:00	15:30:00	\N
2863	\N	2V1A	B305	UCS321	P	ARN	MONDAY	8	13:50:00	15:30:00	\N
2871	\N	2V1B	B105	UVD301	P	\N	THURSDAY	8	13:50:00	15:30:00	\N
2872	\N	2V1D	F314	UTA016	P	SCS	THURSDAY	8	13:50:00	15:30:00	First Week
2874	\N	2V1A	B107	UVD301	T	MKA	THURSDAY	10	15:30:00	16:20:00	\N
2876	\N	2V1A	B107	UEC612	T	BG	THURSDAY	11	16:20:00	17:10:00	\N
2899	\N	2I1B	L209	UTA018	P	\N	FRIDAY	8	13:50:00	15:30:00	\N
2826	\N	2O3A	B305	UCS321	P	RHL	THURSDAY	10	15:30:00	17:10:00	\N
2841	\N	2O3A	C327	UNC302	P	TSP	WEDNESDAY	10	15:30:00	17:10:00	\N
2881	\N	2V1B	F301	UVD301	T	MKA	TUESDAY	8	13:50:00	14:40:00	\N
2882	\N	2V1C	B107	UEC612	T	\N	TUESDAY	8	13:50:00	14:40:00	\N
2842	\N	2O3B	C328	UNC401	P	SSK	WEDNESDAY	10	15:30:00	17:10:00	\N
2886	2V1	\N	\N	MKA	L	\N	TUESDAY	11	16:20:00	17:10:00	\N
2893	2I1	\N	\N	BEST-E	L	\N	FRIDAY	1	08:00:00	08:50:00	\N
2894	2I1	\N	F209	BEST3.	L	AM	FRIDAY	3	09:40:00	10:30:00	\N
2843	\N	2O3C	C334	UEC304	P	MKR	WEDNESDAY	10	15:30:00	17:10:00	\N
2900	2I1	\N	CAD-1 LAB	BEST-E	L	MBD	FRIDAY	8	13:50:00	14:40:00	\N
2901	2I1	\N	CAD-1 LAB	BEST-E	L	RKS	FRIDAY	8	13:50:00	14:40:00	\N
2902	2I1	\N	CAD-1 LAB	BEST-E	L	MBD	FRIDAY	9	14:40:00	15:30:00	\N
2903	2I1	\N	CAD-1 LAB	BEST-E	L	RKS	FRIDAY	9	14:40:00	15:30:00	\N
2851	\N	2V1A	C325	UEC612	P	AS	FRIDAY	10	15:30:00	17:10:00	\N
2852	\N	2V1C	B105	UVD301	P	\N	FRIDAY	10	15:30:00	17:10:00	\N
2907	2I1	\N	\N	BEST-E	L	\N	MONDAY	4	10:30:00	11:20:00	\N
2909	2I1	\N	BSL	BEST-S	L	\N	MONDAY	5	11:20:00	12:10:00	\N
2875	\N	2V1D	G203	UMA035	P	RJD	THURSDAY	10	15:30:00	17:10:00	\N
2884	\N	2V1A	B105	UVD301	P	\N	TUESDAY	10	15:30:00	17:10:00	\N
2906	2I1	\N	F103	UTA018	L	DEM	MONDAY	3	09:40:00	10:30:00	\N
2861	2V1	\N	B302	UVD301	L	MKA	MONDAY	5	11:20:00	12:10:00	\N
2910	2I1	\N	F103	UMT306	L	RAR	MONDAY	8	13:50:00	14:40:00	\N
2911	2I1	\N	F103	BEST3.	L	AM	MONDAY	9	14:40:00	15:30:00	\N
2877	2V1	\N	B302	UMA035	L	TV	TUESDAY	3	09:40:00	10:30:00	\N
2827	2O3	\N	B305	UEC304	L	ARP	TUESDAY	3	09:40:00	10:30:00	\N
2878	2V1	\N	B302	UCS321	L	ARN	TUESDAY	4	10:30:00	11:20:00	\N
2879	2V1	\N	B302	UVD302	L	ARP	TUESDAY	5	11:20:00	12:10:00	\N
2880	2V1	\N	B302	UVD301	L	MKA	TUESDAY	6	12:10:00	13:00:00	\N
2829	2O3	\N	B305	UNC401	L	ANS	TUESDAY	8	13:50:00	14:40:00	\N
2883	2V1	\N	B302	UEC612	L	GPK	TUESDAY	9	14:40:00	15:30:00	\N
2830	2O3	\N	B305	UCS321	L	RHL	TUESDAY	9	14:40:00	15:30:00	\N
2837	2O3	\N	B305	UNC501	L	MJS	WEDNESDAY	5	11:20:00	12:10:00	\N
2838	2O3	\N	B305	UNC305	L	PK	WEDNESDAY	6	12:10:00	13:00:00	\N
2867	2V1	\N	B302	UMA035	L	TV	THURSDAY	3	09:40:00	10:30:00	\N
2868	2V1	\N	B302	UEC612	L	GPK	THURSDAY	4	10:30:00	11:20:00	\N
2870	2V1	\N	B302	UVD302	L	ARP	THURSDAY	6	12:10:00	13:00:00	\N
2845	2V1	\N	B305	UMA035	L	TV	FRIDAY	3	09:40:00	10:30:00	\N
2895	2I1	\N	F103	UMA034	L	NK	FRIDAY	4	10:30:00	11:20:00	\N
2846	2V1	\N	B305	UVD302	L	ARP	FRIDAY	4	10:30:00	11:20:00	\N
2847	2V1	\N	B305	UEC612	L	GPK	FRIDAY	5	11:20:00	12:10:00	\N
2848	2V1	\N	B305	UVD301	L	MKA	FRIDAY	6	12:10:00	13:00:00	\N
2885	\N	2V1D	C325	UEC612	P	BG	TUESDAY	10	15:30:00	17:10:00	\N
2891	\N	2V1C	G203	UMA035	P	TA17	WEDNESDAY	10	15:30:00	17:10:00	\N
2904	\N	2I1D	G201	UMA034	P	RA7	FRIDAY	10	15:30:00	17:10:00	\N
2854	\N	2V1A	F314	UTA016	P	APS	MONDAY	3	09:40:00	11:20:00	First Week
2873	\N	2V1D	F314	UTA016	P	\N	THURSDAY	8	13:50:00	15:30:00	First Week
2913	2I1	\N	F103	BEST-E	L	\N	THURSDAY	1	08:00:00	08:50:00	\N
2914	2I1	\N	F103	BEST-E	L	\N	THURSDAY	2	08:50:00	09:40:00	\N
413	\N	1A2B	G141	UCB009	P	TA7	MONDAY	1	08:00:00	09:40:00	\N
2916	\N	2I1B	F209	UES009	T	SSD	THURSDAY	4	10:30:00	11:20:00	\N
414	\N	1A2C	G253A	UCB009	P	TA2	MONDAY	1	08:00:00	09:40:00	\N
2918	\N	2I1C	F210	UES009	T	SSD	THURSDAY	5	11:20:00	12:10:00	\N
2952	\N	2H1C	CAD-1 LAB	BEST-E	P	RSJ	FRIDAY	2	08:50:00	10:30:00	Second Week
2925	\N	2I1B	BHL	BEST-S	P	VPR	TUESDAY	3	09:40:00	11:20:00	Second Week
2926	2I1	\N	F209	BEST3.	L	AM	TUESDAY	3	09:40:00	10:30:00	\N
2929	2I1	\N	F209	BEST3.	L	AM	TUESDAY	4	10:30:00	11:20:00	\N
2924	\N	2I1B	BPL	BEST-S	P	JS	TUESDAY	3	09:40:00	11:20:00	Week 3
2992	\N	2H1A	CAD-2	BEST-E	P	MBD	WEDNESDAY	3	09:40:00	11:20:00	First Week
2993	\N	2H1A	CAD-2	BEST-E	P	RSJ	WEDNESDAY	3	09:40:00	11:20:00	Second Week
2936	2I1	\N	F103	BEST-E	L	\N	WEDNESDAY	3	09:40:00	10:30:00	\N
2951	\N	2H1C	CAD-1 LAB	BEST-E	P	MBD	FRIDAY	2	08:50:00	10:30:00	First Week
2928	\N	2I1C	\N	BEST-E	P	\N	TUESDAY	4	10:30:00	12:10:00	Second Week
2970	\N	2H1A	F102	UCS321	P	\N	THURSDAY	4	10:30:00	12:10:00	\N
2941	\N	2I1D	F209	UES009	T	MDS	WEDNESDAY	8	13:50:00	14:40:00	\N
2919	\N	2I1D	\N	UMT306	P	RAW	THURSDAY	5	11:20:00	13:00:00	\N
2931	\N	2I1D	BHL	BEST-S	P	VPR	TUESDAY	5	11:20:00	13:00:00	Second Week
2944	\N	2I1A	F209	UES009	T	SSD	WEDNESDAY	9	14:40:00	15:30:00	\N
2930	\N	2I1D	BPL	BEST-S	P	SNP	TUESDAY	5	11:20:00	13:00:00	Week 3
2940	\N	2I1C	\N	UMT306	P	RAW	WEDNESDAY	8	13:50:00	15:30:00	\N
2972	\N	2H1A	BPL	BEST-S	P	JS	THURSDAY	8	13:50:00	15:30:00	Week 3
2973	\N	2H1A	BSL	BEST-S	P	\N	THURSDAY	8	13:50:00	15:30:00	Second Week
2974	\N	2H1B	H108	UME309	P	HPS	THURSDAY	8	13:50:00	15:30:00	\N
2955	2H1	\N	F210	BEST3.	L	MKD	FRIDAY	6	12:10:00	13:00:00	\N
2975	\N	2H1C	H108	UME309	P	RKS	THURSDAY	8	13:50:00	15:30:00	\N
2957	2H1	\N	F102	BEST-E	L	\N	MONDAY	2	08:50:00	09:40:00	\N
2958	2H1	\N	F102	BEST-E	L	\N	MONDAY	3	09:40:00	10:30:00	\N
2959	2H1	\N	F102	BEST-S	L	\N	MONDAY	4	10:30:00	11:20:00	\N
2963	\N	2H1A	LAB	BEST-E	P	\N	MONDAY	9	14:40:00	16:20:00	\N
2961	\N	2H1A	F209	UME517	T	PCY	MONDAY	8	13:50:00	14:40:00	\N
2962	2H1	\N	F210	BEST3.	L	RJS	MONDAY	8	13:50:00	14:40:00	\N
2964	\N	2H1B	F210	UME517	T	PCY	MONDAY	9	14:40:00	15:30:00	\N
2965	2H1	\N	F209	BEST3.	L	RJS	MONDAY	9	14:40:00	15:30:00	\N
2966	2H1	\N	\N	PN/RF1	L	\N	MONDAY	10	15:30:00	16:20:00	\N
2912	\N	2I1D	L209	UTA018	P	YAD-RA	MONDAY	10	15:30:00	17:10:00	\N
2934	\N	2I1A	F103	UCS321	P	KV	TUESDAY	10	15:30:00	17:10:00	\N
2947	\N	2I1B	\N	UMT306	P	RAR	WEDNESDAY	10	15:30:00	17:10:00	\N
2971	\N	2H1A	\N	JY	T	\N	THURSDAY	5	11:20:00	12:10:00	\N
2980	\N	2H1C	G309	UMA034	T	\N	TUESDAY	1	08:00:00	08:50:00	\N
2976	\N	2H1A	G307	UMA034	P	JPR	THURSDAY	10	15:30:00	17:10:00	\N
2977	\N	2H1B	G201	UMA034	P	MKS	THURSDAY	10	15:30:00	17:10:00	\N
2979	\N	2H1C	BHL	BEST-S	P	SUTK	THURSDAY	10	15:30:00	17:10:00	Second Week
2978	\N	2H1C	BPL	BEST-S	P	SNP	THURSDAY	10	15:30:00	17:10:00	Week 3
2927	\N	2I1C	\N	BEST-E	P	PN	TUESDAY	4	10:30:00	12:10:00	First Week
2986	\N	2H1C	F209	UME517	T	TN	TUESDAY	9	14:40:00	15:30:00	\N
2987	\N	2H1C	F209	UES009	T	KKH	TUESDAY	10	15:30:00	16:20:00	\N
2994	\N	2H1C	F209	UME309	T	HPS	WEDNESDAY	3	09:40:00	10:30:00	\N
2960	2H1	\N	F102	UMA034	L	MKS	MONDAY	5	11:20:00	12:10:00	\N
2981	2H1	\N	F102	UMA034	L	MKS	TUESDAY	3	09:40:00	10:30:00	\N
2982	2H1	\N	F102	UES009	L	KKH	TUESDAY	4	10:30:00	11:20:00	\N
2983	2H1	\N	F102	UME309	L	RKS	TUESDAY	5	11:20:00	12:10:00	\N
2984	2H1	\N	F102	BEST3.	L	RJS	TUESDAY	6	12:10:00	13:00:00	\N
2985	2H1	\N	F104	UME517	L	PCY	TUESDAY	8	13:50:00	14:40:00	\N
2932	2I1	\N	F103	BEST3.	L	AM	TUESDAY	8	13:50:00	14:40:00	\N
2933	2I1	\N	F103	UMT306	L	RAR	TUESDAY	9	14:40:00	15:30:00	\N
2935	2I1	\N	F103	UTA018	L	DEM	WEDNESDAY	2	08:50:00	09:40:00	\N
2995	2H1	\N	F102	UES009	L	KKH	WEDNESDAY	4	10:30:00	11:20:00	\N
2938	2I1	\N	F103	UMA034	L	NK	WEDNESDAY	5	11:20:00	12:10:00	\N
2939	2I1	\N	F103	UES009	L	SSD	WEDNESDAY	6	12:10:00	13:00:00	\N
2942	2I1	\N	CAD-1 LAB	BEST-E	L	MDS	WEDNESDAY	8	13:50:00	14:40:00	\N
2945	2I1	\N	CAD-1	BEST-E	L	RAW	WEDNESDAY	9	14:40:00	15:30:00	\N
2946	2I1	\N	CAD-1	BEST-E	L	RAW	WEDNESDAY	9	14:40:00	15:30:00	\N
2948	2I1	\N	BSL	BEST-S	L	ISD	WEDNESDAY	10	15:30:00	16:20:00	\N
2967	2H1	\N	F102	BEST3.	L	RJS	THURSDAY	1	08:00:00	08:50:00	\N
2968	2H1	\N	F102	UME517	L	PCY	THURSDAY	2	08:50:00	09:40:00	\N
2969	2H1	\N	F102	UCS321	L	JYT	THURSDAY	3	09:40:00	10:30:00	\N
2915	2I1	\N	F103	UES009	L	SSD	THURSDAY	3	09:40:00	10:30:00	\N
2917	2I1	\N	\N	BEST-E	L	SSD	THURSDAY	4	10:30:00	11:20:00	\N
2920	2I1	\N	F103	UTA018	L	DEM	THURSDAY	8	13:50:00	14:40:00	\N
2921	2I1	\N	F103	UMA034	L	NK	THURSDAY	9	14:40:00	15:30:00	\N
2922	2I1	\N	F103	UCS321	L	KV	THURSDAY	10	15:30:00	16:20:00	\N
2953	2H1	\N	F102	UCS321	L	JYT	FRIDAY	3	09:40:00	10:30:00	\N
2954	2H1	\N	F102	UME309	L	RKS	FRIDAY	4	10:30:00	11:20:00	\N
415	\N	1A2D	L007	UES103	P	KNK-RA	MONDAY	1	08:00:00	09:40:00	\N
416	\N	1A2E	L008	UES103	P	MNK-RA	MONDAY	1	08:00:00	09:40:00	\N
3002	\N	2H1A	F209	UES009	T	KKH	WEDNESDAY	10	15:30:00	16:20:00	\N
3003	\N	2H1B	F210	UME309	T	RKS	WEDNESDAY	10	15:30:00	16:20:00	\N
3004	\N	2H1A	F209	UME309	T	RKS	WEDNESDAY	11	16:20:00	17:10:00	\N
3005	\N	2H1B	F210	UES009	T	KKH	WEDNESDAY	11	16:20:00	17:10:00	\N
3021	\N	2W1C	L209	UTA018	P	JSR-CRA	MONDAY	3	09:40:00	11:20:00	\N
3022	\N	2W1D	CAM	URA302	P	GDS	MONDAY	3	09:40:00	11:20:00	\N
3008	\N	2H2B	F210	UME517	T	TN	FRIDAY	4	10:30:00	11:20:00	\N
3009	\N	2H2C	F209	UES009	T	NK	FRIDAY	4	10:30:00	11:20:00	\N
3031	\N	2W1A	L209	UTA018	P	DEM	THURSDAY	3	09:40:00	11:20:00	\N
3011	\N	2H2B	F210	UES009	T	NK	FRIDAY	5	11:20:00	12:10:00	\N
3032	\N	2W1B	CAM	URA302	P	MAA	THURSDAY	3	09:40:00	11:20:00	\N
3033	\N	2W1C	\N	URAXXX	P	GB	THURSDAY	3	09:40:00	11:20:00	\N
3015	\N	2H2C	F209	UME309	T	HPS	FRIDAY	6	12:10:00	13:00:00	\N
3051	\N	2W1D	L209	UTA018	P	SBH	TUESDAY	3	09:40:00	11:20:00	\N
3012	\N	2W1C	D102	UMA401	P	AM	FRIDAY	5	11:20:00	13:00:00	\N
3026	\N	2W1C	F209	URAXXX	T	GGS	MONDAY	5	11:20:00	12:10:00	\N
3024	\N	2W1A	\N	URAXXX	P	NG	MONDAY	5	11:20:00	13:00:00	\N
3028	\N	2W1D	F210	URAXXX	T	GGS	MONDAY	6	12:10:00	13:00:00	\N
3025	\N	2W1B	G201	UMA034	P	NK	MONDAY	5	11:20:00	13:00:00	\N
3040	\N	2W1C	G204	UMA034	P	NK	THURSDAY	5	11:20:00	13:00:00	\N
3041	\N	2W1D	\N	URAXXX	P	SSK	THURSDAY	5	11:20:00	13:00:00	\N
3068	\N	2H2B	G203	UMA034	P	JPR	WEDNESDAY	5	11:20:00	13:00:00	\N
3036	\N	2H2A	F210	UME517	T	TN	THURSDAY	4	10:30:00	11:20:00	\N
3000	\N	2H1C	\N	BEST-E	P	SVG	WEDNESDAY	9	14:40:00	16:20:00	First Week
2999	\N	2H1B	BSL	BEST-S	P	\N	WEDNESDAY	8	13:50:00	15:30:00	Second Week
3039	\N	2W1A	F209	URAXXX	T	NG	THURSDAY	5	11:20:00	12:10:00	\N
3055	\N	2H2A	F102	UCS321	P	\N	TUESDAY	8	13:50:00	15:30:00	\N
3043	\N	2W1B	F210	URAXXX	T	NG	THURSDAY	6	12:10:00	13:00:00	\N
3071	\N	2W1A	CAM	URA302	P	DMG	WEDNESDAY	8	13:50:00	15:30:00	\N
3072	\N	2W1B	L201	UTA018	P	JSR-CRA	WEDNESDAY	8	13:50:00	15:30:00	\N
3001	\N	2H1C	\N	BEST-E	P	\N	WEDNESDAY	9	14:40:00	16:20:00	Second Week
3017	\N	2W1D	G309	UMA401	P	TA37	FRIDAY	10	15:30:00	17:10:00	\N
3047	\N	2H2A	G309	UMA034	P	MKR	THURSDAY	10	15:30:00	17:10:00	\N
3052	2H2	\N	F103	BEST-E	L	\N	TUESDAY	3	09:40:00	10:30:00	\N
3058	\N	2W1A	G309	UMA034	P	MKS	TUESDAY	10	15:30:00	17:10:00	\N
3059	\N	2W1B	CAD-2	UMA401	P	AM	TUESDAY	10	15:30:00	17:10:00	\N
3056	\N	2H2A	\N	JY	T	\N	TUESDAY	9	14:40:00	15:30:00	\N
3057	\N	2H2A	F210	UME309	T	SSM	TUESDAY	10	15:30:00	16:20:00	\N
3062	\N	2H2A	F210	UES009	T	KKH	TUESDAY	11	16:20:00	17:10:00	\N
3063	\N	2H2B	F209	UME309	T	SSM	TUESDAY	11	16:20:00	17:10:00	\N
3060	\N	2W1C	CAD-1	UMT404	P	SFL	TUESDAY	10	15:30:00	17:10:00	\N
3061	\N	2W1D	G307	UMA034	P	RA5	TUESDAY	10	15:30:00	17:10:00	\N
3070	\N	2H2C	F210	UME517	T	TN	WEDNESDAY	6	12:10:00	13:00:00	\N
3075	\N	2W1A	D102	UMA401	P	PJS	WEDNESDAY	10	15:30:00	17:10:00	\N
3076	\N	2W1B	\N	URAXXX	P	PNK	WEDNESDAY	10	15:30:00	17:10:00	\N
2998	\N	2H1B	BPL	BEST-S	P	SNP	WEDNESDAY	8	13:50:00	15:30:00	Week 3
3027	2H2	\N	F103	UES009	L	GGS	MONDAY	5	11:20:00	12:10:00	\N
3049	2H2	\N	F103	BEST-S	L	JS	TUESDAY	1	08:00:00	08:50:00	\N
3050	2H2	\N	F103	BEST-E	L	SVG	TUESDAY	2	08:50:00	09:40:00	\N
3053	2H2	\N	F103	UME309	L	SBH	TUESDAY	4	10:30:00	11:20:00	\N
3054	2H2	\N	F103	UMA034	L	JPR	TUESDAY	5	11:20:00	12:10:00	\N
3067	2H2	\N	BSL	BEST-S	L	RKR	WEDNESDAY	3	09:40:00	10:30:00	\N
2996	2H1	\N	F102	UME309	L	RKS	WEDNESDAY	5	11:20:00	12:10:00	\N
3069	2H2	\N	BSL	BEST-S	L	NG	WEDNESDAY	5	11:20:00	12:10:00	\N
2997	2H1	\N	F102	UMA034	L	MKS	WEDNESDAY	6	12:10:00	13:00:00	\N
3073	2H2	\N	F103	UME309	L	CAM	WEDNESDAY	8	13:50:00	14:40:00	\N
3074	2H2	\N	F103	UME517	L	JSR-CRA	WEDNESDAY	9	14:40:00	15:30:00	\N
3079	2H2	\N	F103	UCS321	L	CAM	WEDNESDAY	10	15:30:00	16:20:00	\N
3080	2H2	\N	B302	BEST3.	L	RKR	WEDNESDAY	11	16:20:00	17:10:00	\N
3030	2H2	\N	F209	BEST3.	L	PJS	THURSDAY	2	08:50:00	09:40:00	\N
3034	2H2	\N	CAD-2 LAB	BEST-E	L	MOM	THURSDAY	3	09:40:00	10:30:00	\N
3037	2H2	\N	CAD-2 LAB	BEST-E	L	GB	THURSDAY	4	10:30:00	11:20:00	\N
3038	2H2	\N	CAD-2 LAB	BEST-E	L	GB	THURSDAY	4	10:30:00	11:20:00	\N
3042	2H2	\N	F103	UMA034	L	MOM	THURSDAY	5	11:20:00	12:10:00	\N
3044	2H2	\N	F103	UME517	L	SSK	THURSDAY	6	12:10:00	13:00:00	\N
3045	2H2	\N	F102	UCS321	L	NK	THURSDAY	8	13:50:00	14:40:00	\N
3046	2H2	\N	F102	BEST3.	L	DEM	THURSDAY	9	14:40:00	15:30:00	\N
3048	2H2	\N	\N	BESTEE	L	NG	THURSDAY	10	15:30:00	16:20:00	\N
3006	2H2	\N	F103	UES009	L	DMG	FRIDAY	2	08:50:00	09:40:00	\N
3007	2H2	\N	F103	UME309	L	NG	FRIDAY	3	09:40:00	10:30:00	\N
3010	2H2	\N	\N	BEST-E	L	RKR	FRIDAY	4	10:30:00	11:20:00	\N
3013	2H2	\N	CAD-1 LAB	BEST-E	L	NK	FRIDAY	5	11:20:00	12:10:00	\N
3016	2H2	\N	\N	BEST-E	L	NK	FRIDAY	8	13:50:00	14:40:00	\N
417	\N	1A2F	L010	UES103	P	ISS-RA	MONDAY	1	08:00:00	09:40:00	\N
3083	\N	3X1A	L103	UAI504	P	\N	FRIDAY	3	09:40:00	11:20:00	\N
3084	\N	3X1C	L501	UCS503	P	SAN-RA	FRIDAY	3	09:40:00	11:20:00	\N
3092	\N	3X1A	L501	UCS503	P	JEE-RA	MONDAY	5	11:20:00	13:00:00	\N
3093	\N	3X1B	L307	UAI502	P	SJ	MONDAY	5	11:20:00	13:00:00	\N
3094	\N	3X1C	L430	UAI501	P	\N	MONDAY	5	11:20:00	13:00:00	\N
3095	\N	3X1E	L103	UAI504	P	\N	MONDAY	5	11:20:00	13:00:00	\N
3150	\N	3G1C	LAB	UBT518	P	\N	FRIDAY	7	13:00:00	14:40:00	\N
3107	3X1	\N	\N	JS	L	\N	TUESDAY	2	08:50:00	09:40:00	\N
3085	\N	3X1B	L430	UAI501	P	\N	FRIDAY	8	13:50:00	15:30:00	\N
3086	\N	3X1D	L105	UCS503	P	HDK-RA	FRIDAY	8	13:50:00	15:30:00	\N
3087	\N	3X1E	L104	UCS503	P	ANU-RA	FRIDAY	8	13:50:00	15:30:00	\N
3140	\N	3J1A	B211	UBM505	P	SKS	TUESDAY	8	13:50:00	15:30:00	\N
3112	\N	3X1A	L430	UAI501	P	ASA	TUESDAY	10	15:30:00	17:10:00	\N
3113	\N	3X1C	L103	UAI504	P	SHS	TUESDAY	10	15:30:00	17:10:00	\N
3120	\N	3X1D	L009	UAI502	P	SJ	WEDNESDAY	10	15:30:00	17:10:00	\N
3122	\N	3J1A	E307	UBM505	T	SKS	FRIDAY	3	09:40:00	10:30:00	\N
3124	3J1	\N	C323	UBMXXX	L	\N	FRIDAY	5	11:20:00	12:10:00	\N
3125	\N	3J1A	E307	UEI614	T	MIS	FRIDAY	9	14:40:00	15:30:00	\N
3131	\N	3J1A	C323	UBM605	P	ASG	MONDAY	10	15:30:00	17:10:00	\N
3130	\N	3J1A	E307	UBM504	T	DM	MONDAY	9	14:40:00	15:30:00	\N
3135	\N	3J1A	E307	UEI831	T	DBM	THURSDAY	6	12:10:00	13:00:00	\N
3147	\N	3G1A	F208	UBT514	T	TA	FRIDAY	2	08:50:00	09:40:00	\N
3148	\N	3G1B	F208	UBT517	T	BB	FRIDAY	3	09:40:00	10:30:00	\N
3151	3G1	\N	LAB	FIRSTF	L	\N	FRIDAY	8	13:50:00	14:40:00	\N
3152	3G1	\N	\N	N	L	\N	FRIDAY	9	14:40:00	15:30:00	\N
3154	3G1	\N	LAB	FIRSTF	L	\N	FRIDAY	11	16:20:00	17:10:00	\N
3155	3G1	\N	\N	VKH	L	\N	FRIDAY	12	17:10:00	18:00:00	\N
3141	\N	3J1A	B213	UEI614	P	MIS	TUESDAY	10	15:30:00	17:10:00	\N
3153	\N	3G1D	LAB	UBT518	P	\N	FRIDAY	10	15:30:00	17:10:00	\N
3158	3G1	\N	F208	UBT513	L	\N	MONDAY	5	11:20:00	12:10:00	\N
3161	\N	3G1A	F208	UTA025	P	\N	MONDAY	10	15:30:00	17:10:00	\N
3160	\N	3G1C	F208	UBT517	T	BB	MONDAY	9	14:40:00	15:30:00	\N
3162	3G1	\N	\N	RM	L	\N	MONDAY	11	16:20:00	17:10:00	\N
3163	3G1	\N	F208	UBT513	L	\N	THURSDAY	3	09:40:00	10:30:00	\N
3097	\N	3X1A	L009	UCS539	P	ROS	MONDAY	12	17:10:00	18:50:00	\N
3098	\N	3X1B	L208	UCS539	P	ROS	MONDAY	12	17:10:00	18:50:00	\N
3166	3G1	\N	F208	UBT514	L	\N	THURSDAY	9	14:40:00	15:30:00	\N
3168	3G1	\N	\N	AKU	L	\N	THURSDAY	11	16:20:00	17:10:00	\N
3101	3X1	\N	LT303	UCS531	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
3149	3G1	\N	F307	UBT512	L	\N	FRIDAY	4	10:30:00	11:20:00	Second Week
3157	3G1	\N	F208	UBT521	L	AKU	MONDAY	4	10:30:00	11:20:00	\N
3159	3G1	\N	F208	UBT516	L	VKH	MONDAY	6	12:10:00	13:00:00	\N
3128	3J1	\N	E307	UEI831	L	DBM	MONDAY	7	13:00:00	13:50:00	\N
3169	3G1	\N	F208	UBT517	L	BB	TUESDAY	2	08:50:00	09:40:00	\N
3136	3J1	\N	E307	UEI614	L	MIS	TUESDAY	2	08:50:00	09:40:00	\N
3170	3G1	\N	F208	UBT516	L	VKH	TUESDAY	3	09:40:00	10:30:00	\N
3137	3J1	\N	E307	UBMXXX	L	DBD	TUESDAY	3	09:40:00	10:30:00	\N
3171	3G1	\N	F208	UBT515	L	MSR	TUESDAY	4	10:30:00	11:20:00	\N
3138	3J1	\N	E307	UBM505	L	SKS	TUESDAY	4	10:30:00	11:20:00	\N
3139	3J1	\N	E307	UBM504	L	DM	TUESDAY	5	11:20:00	12:10:00	\N
3142	3J1	\N	E307	UBM605	L	ASG	WEDNESDAY	2	08:50:00	09:40:00	\N
3143	3J1	\N	E307	UBM504	L	DM	WEDNESDAY	3	09:40:00	10:30:00	\N
3144	3J1	\N	E307	UBM505	L	SKS	WEDNESDAY	4	10:30:00	11:20:00	\N
3145	3J1	\N	E307	UBMXXX	L	DBD	WEDNESDAY	5	11:20:00	12:10:00	\N
3146	3J1	\N	E307	UEI614	L	MIS	WEDNESDAY	6	12:10:00	13:00:00	\N
3132	3J1	\N	E307	UEI614	L	MIS	THURSDAY	3	09:40:00	10:30:00	\N
3164	3G1	\N	F208	UBT521	L	AKU	THURSDAY	4	10:30:00	11:20:00	\N
3133	3J1	\N	E307	UBM605	L	ASG	THURSDAY	4	10:30:00	11:20:00	\N
3165	3G1	\N	F208	UTA025	L	RM	THURSDAY	5	11:20:00	12:10:00	\N
3134	3J1	\N	E307	UEI831	L	DBM	THURSDAY	5	11:20:00	12:10:00	\N
3123	3J1	\N	E307	UBM505	L	SKS	FRIDAY	4	10:30:00	11:20:00	\N
3126	3J1	\N	E307	UBM605	L	ASG	FRIDAY	10	15:30:00	16:20:00	\N
3127	3J1	\N	E307	UEI831	L	DBM	FRIDAY	11	16:20:00	17:10:00	\N
3090	3X1	\N	T106	UAI502	L	SJ	MONDAY	3	09:40:00	10:30:00	\N
3091	3X1	\N	T106	UAI501	L	ASA	MONDAY	4	10:30:00	11:20:00	\N
3109	3X1	\N	LT402	UAI501	L	ASA	TUESDAY	4	10:30:00	11:20:00	\N
3110	3X1	\N	LT402	UCI502	L	SJ	TUESDAY	5	11:20:00	12:10:00	\N
3111	3X1	\N	LT402	UAI504	L	SR	TUESDAY	6	12:10:00	13:00:00	\N
3118	3X1	\N	LP101	UCS503	L	RGB	WEDNESDAY	8	13:50:00	14:40:00	\N
3119	3X1	\N	LP101	UAI504	L	SR	WEDNESDAY	9	14:40:00	15:30:00	\N
3121	3X1	\N	LP101	UCS539	L	ROS	WEDNESDAY	12	17:10:00	18:00:00	\N
3102	3X1	\N	T106	UCS503	L	RGB	THURSDAY	8	13:50:00	14:40:00	\N
3103	3X1	\N	T106	UAI501	L	ASA	THURSDAY	9	14:40:00	15:30:00	\N
3104	3X1	\N	T106	UAI502	L	SJ	THURSDAY	10	15:30:00	16:20:00	\N
3105	3X1	\N	T106	UAI503	L	ABD	THURSDAY	11	16:20:00	17:10:00	\N
3088	3X1	\N	T106	UCS503	L	RGB	FRIDAY	10	15:30:00	16:20:00	\N
3089	3X1	\N	T106	UAI503	L	ABD	FRIDAY	11	16:20:00	17:10:00	\N
3174	3G1	\N	LAB	FIRSTF	L	\N	TUESDAY	8	13:50:00	14:40:00	\N
3175	\N	3G1C	F208	UBT517	T	BB	TUESDAY	9	14:40:00	15:30:00	\N
3176	3G1	\N	\N	PKH	L	\N	TUESDAY	9	14:40:00	15:30:00	\N
3178	3G1	\N	LAB	FIRSTF	L	\N	TUESDAY	11	16:20:00	17:10:00	\N
3179	3G1	\N	\N	AKU	L	\N	TUESDAY	12	17:10:00	18:00:00	\N
453	\N	1A2H	L008	UES103	P	MNK-RA	TUESDAY	1	08:00:00	09:40:00	\N
3225	\N	3A1A	BC125	UCH506	P	NS	THURSDAY	3	09:40:00	11:20:00	\N
3221	\N	3A1B	B119	UCH405	P	SKS	MONDAY	4	10:30:00	12:10:00	\N
3183	\N	3G1D	F208	UBT517	T	BB	WEDNESDAY	9	14:40:00	15:30:00	\N
3185	3G1	\N	\N	RM	L	\N	WEDNESDAY	11	16:20:00	17:10:00	\N
3187	3U1	\N	\N	APH	L	\N	FRIDAY	2	08:50:00	09:40:00	\N
3191	\N	3U1A	E303	UCC503	T	ABD	FRIDAY	6	12:10:00	13:00:00	\N
3197	3U1	\N	\N	LAB2	L	ABD	MONDAY	11	16:20:00	17:10:00	\N
3201	\N	3U1A	E103	UCC504	T	RBB	THURSDAY	6	12:10:00	13:00:00	\N
3217	\N	3A1A	B119	UCH405	P	RM	FRIDAY	5	11:20:00	13:00:00	\N
3218	\N	3A1B	BC125	UCH506	P	PMS	FRIDAY	5	11:20:00	13:00:00	\N
3211	\N	3U1A	E308	UCC501	T	RP	WEDNESDAY	5	11:20:00	12:10:00	\N
3253	\N	3B1A	D122	UCE501	P	APR	FRIDAY	5	11:20:00	13:00:00	\N
3173	\N	3G1B	LAB	UBT518	P	\N	TUESDAY	7	13:00:00	14:40:00	\N
3195	\N	3U1A	F302	UCC521	P	DAS	MONDAY	8	13:50:00	15:30:00	\N
3220	\N	3A1A	E310	UCH501	T	SKA	MONDAY	4	10:30:00	11:20:00	\N
3222	\N	3A1A	E310	UCH401	T	RGU	MONDAY	5	11:20:00	12:10:00	\N
3224	3A1	\N	\N	MDS	L	\N	MONDAY	9	14:40:00	15:30:00	\N
3226	\N	3A1B	E310	UCH401	T	RGU	THURSDAY	3	09:40:00	10:30:00	\N
3227	\N	3A1B	E310	UCH506	T	PMS	THURSDAY	4	10:30:00	11:20:00	\N
3208	\N	3U1A	D117	UCC502	P	TNC	TUESDAY	8	13:50:00	15:30:00	\N
3223	\N	3A1A	F309	UTA025	P	\N	MONDAY	8	13:50:00	15:30:00	\N
3177	\N	3G1A	LAB	UBT518	P	\N	TUESDAY	10	15:30:00	17:10:00	\N
3184	\N	3G1C	F208	UTA025	P	\N	WEDNESDAY	10	15:30:00	17:10:00	\N
3196	\N	3U1A	C218	UCE693	P	ABD	MONDAY	10	15:30:00	17:10:00	\N
3235	\N	3A1A	E310	UCH506	T	PMS	TUESDAY	4	10:30:00	11:20:00	\N
3237	\N	3A1A	E310	UCH405	T	SKS	TUESDAY	5	11:20:00	12:10:00	\N
3203	\N	3U1A	L206	UCC505	P	HAS	THURSDAY	10	15:30:00	17:10:00	\N
3241	3A1	\N	\N	AC	L	\N	TUESDAY	11	16:20:00	17:10:00	\N
3172	3G1	\N	F307	UBT513	L	\N	TUESDAY	5	11:20:00	12:10:00	Second Week
3245	\N	3A1B	E310	UCH405	T	SKS	WEDNESDAY	4	10:30:00	11:20:00	\N
3246	\N	3A1B	E310	UCH501	T	SKA	WEDNESDAY	5	11:20:00	12:10:00	\N
3254	\N	3B1B	E308	UCE513	T	\N	FRIDAY	5	11:20:00	12:10:00	\N
3255	\N	3B1C	F313	UCE513	T	\N	FRIDAY	5	11:20:00	12:10:00	\N
3256	3B1	\N	\N	HS	L	\N	FRIDAY	6	12:10:00	13:00:00	\N
3257	3B1	\N	E103	UCE521	L	ABK	MONDAY	3	09:40:00	10:30:00	\N
3192	3U1	\N	E308	UCC521	L	DAS	MONDAY	3	09:40:00	10:30:00	\N
3258	3B1	\N	E103	UCE511	L	TNC	MONDAY	4	10:30:00	11:20:00	\N
3193	3U1	\N	E308	UCC503	L	HS	MONDAY	4	10:30:00	11:20:00	\N
3259	3B1	\N	E103	UCE501	L	APR	MONDAY	5	11:20:00	12:10:00	\N
3194	3U1	\N	E308	UCC502	L	NEN	MONDAY	5	11:20:00	12:10:00	\N
3233	3A1	\N	E310	UCH506	L	PMS	TUESDAY	2	08:50:00	09:40:00	\N
3204	3U1	\N	E303	UCC503	L	HS	TUESDAY	2	08:50:00	09:40:00	\N
3234	3A1	\N	E310	UCH405	L	SKS	TUESDAY	3	09:40:00	10:30:00	\N
3206	3U1	\N	D115	UTA025	L	APH	TUESDAY	4	10:30:00	11:20:00	\N
3207	3U1	\N	D115	UCC502	L	NEN	TUESDAY	5	11:20:00	12:10:00	\N
3238	3A1	\N	E310	UCH401	L	RGU	TUESDAY	6	12:10:00	13:00:00	\N
3239	3A1	\N	E310	UCH501	L	SKA	TUESDAY	9	14:40:00	15:30:00	\N
3242	3A1	\N	E310	UCH501	L	SKA	WEDNESDAY	2	08:50:00	09:40:00	\N
3180	3G1	\N	F208	UBT516	L	VKH	WEDNESDAY	2	08:50:00	09:40:00	\N
3243	3A1	\N	E310	UCH509	L	AC	WEDNESDAY	3	09:40:00	10:30:00	\N
3181	3G1	\N	F208	UBT517	L	BB	WEDNESDAY	3	09:40:00	10:30:00	\N
3209	3U1	\N	E303	UCC505	L	HAS	WEDNESDAY	3	09:40:00	10:30:00	\N
3182	3G1	\N	F208	UBT516	L	MSR	WEDNESDAY	4	10:30:00	11:20:00	\N
3210	3U1	\N	E312	UC501	L	RP	WEDNESDAY	4	10:30:00	11:20:00	\N
3212	3U1	\N	E303	UCC504	L	RBB	WEDNESDAY	6	12:10:00	13:00:00	\N
3247	3A1	\N	E310	UCH506	L	PMS	WEDNESDAY	9	14:40:00	15:30:00	\N
3213	3U1	\N	F304	UCC521	L	DAS	WEDNESDAY	9	14:40:00	15:30:00	\N
3248	3A1	\N	E310	UCH405	L	SKS	WEDNESDAY	10	15:30:00	16:20:00	\N
3249	3A1	\N	E310	UCH401	L	RGU	WEDNESDAY	11	16:20:00	17:10:00	\N
3198	3U1	\N	E312	UCC502	L	NEN	THURSDAY	3	09:40:00	10:30:00	\N
3199	3U1	\N	E103	UCC501	L	RP	THURSDAY	4	10:30:00	11:20:00	\N
3228	3A1	\N	E102	UTA025	L	MDS	THURSDAY	5	11:20:00	12:10:00	\N
3200	3U1	\N	E103	UCC504	L	RBB	THURSDAY	5	11:20:00	12:10:00	\N
3229	3A1	\N	E310	UCH401	L	RGU	THURSDAY	6	12:10:00	13:00:00	\N
3230	3A1	\N	E310	UCH506	L	PMS	THURSDAY	9	14:40:00	15:30:00	\N
3250	3B1	\N	E103	UCE501	L	APR	FRIDAY	2	08:50:00	09:40:00	\N
3215	3A1	\N	E310	UCH405	L	SKS	FRIDAY	3	09:40:00	10:30:00	\N
3251	3B1	\N	E103	UCE513	L	HS	FRIDAY	3	09:40:00	10:30:00	\N
3188	3U1	\N	E303	UCC504	L	RBB	FRIDAY	3	09:40:00	10:30:00	\N
3216	3A1	\N	E310	UCH501	L	SKA	FRIDAY	4	10:30:00	11:20:00	\N
3252	3B1	\N	E103	UCE512	L	ABD	FRIDAY	4	10:30:00	11:20:00	\N
3189	3U1	\N	E303	UCC503	L	HS	FRIDAY	4	10:30:00	11:20:00	\N
3190	3U1	\N	E303	UCC505	L	HAS	FRIDAY	5	11:20:00	12:10:00	\N
3261	3B1	\N	\N	ABK	L	\N	MONDAY	9	14:40:00	15:30:00	\N
563	\N	1A4A	G114	UCB009	P	TA30	THURSDAY	1	08:00:00	09:40:00	\N
3279	\N	3B1B	C218	UCE693	P	HS	TUESDAY	5	11:20:00	13:00:00	\N
3298	\N	3R1B	L011	UCT501	P	RAJ	FRIDAY	5	11:20:00	13:00:00	\N
3267	\N	3B1A	F111	UCE513	T	\N	THURSDAY	4	10:30:00	11:20:00	\N
3268	3B1	\N	\N	HS	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
3270	\N	3B1B	F312	UCE401	T	DNR	THURSDAY	9	14:40:00	15:30:00	\N
3271	3B1	\N	\N	VVK	L	\N	THURSDAY	9	14:40:00	15:30:00	\N
3299	\N	3R1C	L201	UCT502	P	SUG	FRIDAY	5	11:20:00	13:00:00	\N
3315	\N	3R1A	L201	UCT502	P	SUG	THURSDAY	5	11:20:00	13:00:00	\N
3269	\N	3B1C	F309	UTA025	P	\N	THURSDAY	8	13:50:00	15:30:00	\N
3300	\N	3R1C	E301	UHU042	P	NSD	FRIDAY	8	13:50:00	15:30:00	\N
3278	\N	3B1A	E103	UCE401	T	DNR	TUESDAY	5	11:20:00	12:10:00	\N
3280	\N	3B1A	E103	UCE501	T	APR	TUESDAY	6	12:10:00	13:00:00	\N
3281	\N	3B1C	E103	UCE401	T	DNR	TUESDAY	9	14:40:00	15:30:00	\N
3306	\N	3R1A	L011	UCT501	P	RAJ	MONDAY	8	13:50:00	15:30:00	\N
3307	\N	3R1B	E307	UHU028	P	\N	MONDAY	8	13:50:00	15:30:00	\N
3318	\N	3R1A	F313	UHU028	P	\N	THURSDAY	8	13:50:00	15:30:00	\N
3326	\N	3R1A	E104	UHU026	P	MT	TUESDAY	8	13:50:00	15:30:00	\N
3288	\N	3B1A	E103	UCE512	T	ABD	WEDNESDAY	6	12:10:00	13:00:00	\N
3338	\N	3C1F	L501	UCS503	P	PRM-RA	FRIDAY	8	13:50:00	15:30:00	\N
3291	\N	3B1B	E103	UCE512	T	ABD	WEDNESDAY	10	15:30:00	16:20:00	\N
3292	\N	3B1C	E303	UCE501	T	APR	WEDNESDAY	10	15:30:00	16:20:00	\N
3293	\N	3B1B	E303	UCE501	T	APR	WEDNESDAY	11	16:20:00	17:10:00	\N
3294	\N	3B1C	E103	UCE512	T	ABD	WEDNESDAY	11	16:20:00	17:10:00	\N
3295	\N	3R1A	E106	UCT512	T	\N	FRIDAY	2	08:50:00	09:40:00	\N
3262	\N	3B1A	D117	UCE511	P	TNC	MONDAY	10	15:30:00	17:10:00	\N
3263	\N	3B1C	D122	UCE501	P	\N	MONDAY	10	15:30:00	17:10:00	\N
3302	3R1	\N	E106	UHU028	L	\N	MONDAY	3	09:40:00	10:30:00	\N
3272	\N	3B1B	D122	UCE501	P	\N	THURSDAY	10	15:30:00	17:10:00	\N
3273	\N	3B1C	D117	UCE511	P	TNC	THURSDAY	10	15:30:00	17:10:00	\N
3282	\N	3B1A	D115	UTA025	P	RBB	TUESDAY	10	15:30:00	17:10:00	\N
3308	3R1	\N	\N	GK	L	\N	MONDAY	9	14:40:00	15:30:00	\N
3310	3R1	\N	\N	RR	L	\N	MONDAY	11	16:20:00	17:10:00	\N
3283	\N	3B1C	C218	UCE693	P	NKW	TUESDAY	10	15:30:00	17:10:00	\N
3290	\N	3B1A	C218	UCE693	P	PPB	WEDNESDAY	10	15:30:00	17:10:00	\N
3313	3R1	\N	E106	UHU028	L	\N	THURSDAY	3	09:40:00	10:30:00	\N
3314	3R1	\N	E106	UCT513	L	\N	THURSDAY	4	10:30:00	11:20:00	\N
3319	\N	3R1A	\N	M	T	\N	THURSDAY	9	14:40:00	15:30:00	\N
3320	3R1	\N	L302	UCT512	L	\N	THURSDAY	10	15:30:00	16:20:00	\N
3309	\N	3R1A	E103	UHUXX2	P	\N	MONDAY	10	15:30:00	17:10:00	\N
3348	\N	3C1A	L002	UCS539	P	ROS	MONDAY	12	17:10:00	18:50:00	\N
3327	\N	3R1A	L410	UCT513	T	\N	TUESDAY	10	15:30:00	16:20:00	\N
3297	3R1	\N	E101	UCT513	L	\N	FRIDAY	4	10:30:00	11:20:00	Second Week
3304	3R1	\N	E106	UCT501	L	RAJ	MONDAY	5	11:20:00	12:10:00	\N
3305	3R1	\N	E106	UHU042	L	NSD	MONDAY	6	12:10:00	13:00:00	\N
3274	3B1	\N	E103	UCE501	L	APR	TUESDAY	1	08:00:00	08:50:00	\N
3275	3B1	\N	E103	UCE401	L	DNR	TUESDAY	2	08:50:00	09:40:00	\N
3321	3R1	\N	E106	UHU030	L	SCB	TUESDAY	2	08:50:00	09:40:00	\N
3276	3B1	\N	E103	UCE512	L	ABD	TUESDAY	3	09:40:00	10:30:00	\N
3322	3R1	\N	E106	UCT502	L	SUG	TUESDAY	3	09:40:00	10:30:00	\N
3277	3B1	\N	E103	UCE511	L	TNC	TUESDAY	4	10:30:00	11:20:00	\N
3323	3R1	\N	E106	UCT501	L	RAJ	TUESDAY	4	10:30:00	11:20:00	\N
3284	3B1	\N	E103	UCE401	L	DNR	WEDNESDAY	2	08:50:00	09:40:00	\N
3285	3B1	\N	E103	UCE512	L	ABD	WEDNESDAY	3	09:40:00	10:30:00	\N
3328	3R1	\N	E106	UCT502	L	SUG	WEDNESDAY	3	09:40:00	10:30:00	\N
3286	3B1	\N	E103	UCE511	L	TNC	WEDNESDAY	4	10:30:00	11:20:00	\N
3329	3R1	\N	E106	UCT501	L	RAJ	WEDNESDAY	4	10:30:00	11:20:00	\N
3330	3R1	\N	E106	UHU026	L	SPT	WEDNESDAY	5	11:20:00	12:10:00	\N
3331	3R1	\N	E106	UHU028	L	GK	WEDNESDAY	6	12:10:00	13:00:00	\N
3289	3B1	\N	F206	UCE521	L	ABK	WEDNESDAY	9	14:40:00	15:30:00	\N
3264	3B1	\N	E103	UCE513	L	HS	THURSDAY	1	08:00:00	08:50:00	\N
3311	3R1	\N	LP105	UHUXX2	L	RR	THURSDAY	1	08:00:00	08:50:00	\N
3265	3B1	\N	E103	UCE401	L	DNR	THURSDAY	2	08:50:00	09:40:00	\N
3312	3R1	\N	LP105	UHUXX2	L	RR	THURSDAY	2	08:50:00	09:40:00	\N
3266	3B1	\N	E103	UTA025	L	RBB	THURSDAY	3	09:40:00	10:30:00	\N
3296	3R1	\N	E106	UHU030	L	SCB	FRIDAY	3	09:40:00	10:30:00	\N
3301	3R1	\N	LP108	UHUXX2	L	RR	FRIDAY	10	15:30:00	16:20:00	\N
3339	3C1	\N	LT102	UCS503	L	ASB	MONDAY	1	08:00:00	08:50:00	\N
3340	3C1	\N	LT102	UCS615	L	ABK	MONDAY	2	08:50:00	09:40:00	\N
3341	3C1	\N	LT102	UCS510	L	YAD	MONDAY	3	09:40:00	10:30:00	\N
3342	3C1	\N	LT102	UCS421	L	APB	MONDAY	4	10:30:00	11:20:00	\N
3332	3C1	\N	LT102	UCS615	L	ABK	FRIDAY	1	08:00:00	08:50:00	\N
3333	3C1	\N	LT102	UCS510	L	YAD	FRIDAY	2	08:50:00	09:40:00	\N
3404	\N	3C2B	L430	UCS615	P	KPR	THURSDAY	1	08:00:00	09:40:00	\N
3361	\N	3C1C	L430	UCS615	P	PRK-RA	TUESDAY	3	09:40:00	11:20:00	\N
3351	3C1	\N	LT301	UCS531	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
3362	\N	3C1E	L312	UML501	P	RKG	TUESDAY	3	09:40:00	11:20:00	\N
3397	\N	3C2A	L307	UML501	P	SKK	MONDAY	3	09:40:00	11:20:00	\N
3371	\N	3C1A	L313	UML501	P	\N	WEDNESDAY	5	11:20:00	13:00:00	\N
3372	\N	3C1B	L307	UML501	P	RTS	WEDNESDAY	5	11:20:00	13:00:00	\N
3373	\N	3C1C	L102	UCS553	P	SAU	WEDNESDAY	5	11:20:00	13:00:00	\N
3374	\N	3C1D	L501	UCS503	P	ANU-RA	WEDNESDAY	5	11:20:00	13:00:00	\N
3375	\N	3C1E	L104	UCS503	P	SKH-RA	WEDNESDAY	5	11:20:00	13:00:00	\N
3376	\N	3C1F	L312	UML501	P	KUA-RA	WEDNESDAY	5	11:20:00	13:00:00	\N
3377	\N	3C1G	L105	UCS503	P	TAG	WEDNESDAY	5	11:20:00	13:00:00	\N
3378	\N	3C1H	L308	UML501	P	AKN-RA	WEDNESDAY	5	11:20:00	13:00:00	\N
3353	\N	3C1D	L409	UCS615	P	PRK-RA	THURSDAY	8	13:50:00	15:30:00	\N
3354	\N	3C1E	L408	UCS615	P	KML-RA	THURSDAY	8	13:50:00	15:30:00	\N
3355	\N	3C1G	L103	UCS553	P	CHC-RA	THURSDAY	8	13:50:00	15:30:00	\N
3379	\N	3C1C	L313	UML501	P	AKS-RA	WEDNESDAY	8	13:50:00	15:30:00	\N
3380	\N	3C1D	L307	UML501	P	JBD	WEDNESDAY	8	13:50:00	15:30:00	\N
3381	\N	3C1E	L103	UCS553	P	KNP-RA	WEDNESDAY	8	13:50:00	15:30:00	\N
3382	\N	3C1F	L408	UCS615	P	ANP	WEDNESDAY	8	13:50:00	15:30:00	\N
3383	\N	3C1G	L308	UML501	P	AMR-RA	WEDNESDAY	8	13:50:00	15:30:00	\N
3384	\N	3C1H	L105	UCS503	P	ABH-RA	WEDNESDAY	8	13:50:00	15:30:00	\N
3407	3C2	\N	LT301	UCS531	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
3409	\N	3C2B	L402	UCS553	P	\N	THURSDAY	8	13:50:00	15:30:00	\N
3410	\N	3C2C	L313	UML501	P	SKK	THURSDAY	8	13:50:00	15:30:00	\N
3356	\N	3C1A	L401	UCS553	P	DEG-RA	THURSDAY	10	15:30:00	17:10:00	\N
3357	\N	3C1B	L402	UCS553	P	MNK	THURSDAY	10	15:30:00	17:10:00	\N
3358	\N	3C1C	L104	UCS503	P	ROS	THURSDAY	10	15:30:00	17:10:00	\N
3421	\N	3C2A	L105	UCS503	P	SKH-RA	TUESDAY	10	15:30:00	17:10:00	\N
3422	\N	3C2B	L501	UCS503	P	ANU-RA	TUESDAY	10	15:30:00	17:10:00	\N
3423	\N	3C2C	L402	UCS553	P	SAU	TUESDAY	10	15:30:00	17:10:00	\N
3430	\N	3C2C	L430	UCS615	P	GAU-RA	WEDNESDAY	10	15:30:00	17:10:00	\N
3402	\N	3C2A	L007	UCS539	P	ROS	MONDAY	12	17:10:00	18:50:00	\N
3352	3C1	\N	LT301	UCS531	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
3408	3C2	\N	LT301	UCS531	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
3433	3C3	\N	LT401	UCS421	L	\N	FRIDAY	6	12:10:00	13:00:00	\N
3396	3C2	\N	LT402	UCS421	L	APB	MONDAY	2	08:50:00	09:40:00	\N
3359	3C1	\N	LT102	UCS510	L	YAD	TUESDAY	1	08:00:00	08:50:00	\N
3360	3C1	\N	LT102	UCS421	L	APB	TUESDAY	2	08:50:00	09:40:00	\N
3364	3C1	\N	LT102	UCS503	L	ASB	TUESDAY	7	13:00:00	13:50:00	\N
3418	3C2	\N	LT402	UML501	L	SKK	TUESDAY	7	13:00:00	13:50:00	\N
3365	3C1	\N	LT102	UCS615	L	ABK	TUESDAY	8	13:50:00	14:40:00	\N
3419	3C2	\N	LT402	UCS553	L	CHN	TUESDAY	8	13:50:00	14:40:00	\N
3366	3C1	\N	LT102	UML501	L	RKG	TUESDAY	9	14:40:00	15:30:00	\N
3367	3C1	\N	LT102	UCS553	L	MNK	TUESDAY	10	15:30:00	16:20:00	\N
3369	3C1	\N	LT102	UCS503	L	ASB	WEDNESDAY	3	09:40:00	10:30:00	\N
3425	3C2	\N	LT402	UCS503	L	VJY	WEDNESDAY	3	09:40:00	10:30:00	\N
3370	3C1	\N	LT102	UML501	L	RKG	WEDNESDAY	4	10:30:00	11:20:00	\N
3426	3C2	\N	LT402	UCS421	L	APB	WEDNESDAY	4	10:30:00	11:20:00	\N
3427	3C2	\N	LT402	UCS553	L	CHN	WEDNESDAY	7	13:00:00	13:50:00	\N
3428	3C2	\N	LT402	UML501	L	SKK	WEDNESDAY	8	13:50:00	14:40:00	\N
3429	3C2	\N	LT402	UCS510	L	MJU	WEDNESDAY	9	14:40:00	15:30:00	\N
3386	3C1	\N	LT102	UCS421	L	APB	WEDNESDAY	11	16:20:00	17:10:00	\N
3387	3C1	\N	LP101	UCS539	L	ROS	WEDNESDAY	12	17:10:00	18:00:00	\N
3431	3C2	\N	LP101	UCS539	L	ROS	WEDNESDAY	12	17:10:00	18:00:00	\N
3349	3C1	\N	LT102	UCS553	L	MNK	THURSDAY	3	09:40:00	10:30:00	\N
3405	3C2	\N	LT402	UCS510	L	MJU	THURSDAY	3	09:40:00	10:30:00	\N
3350	3C1	\N	LT102	UML501	L	RKG	THURSDAY	4	10:30:00	11:20:00	\N
3406	3C2	\N	LT402	UCS553	L	CHN	THURSDAY	4	10:30:00	11:20:00	\N
3413	3C2	\N	LT402	UCS615	L	ANP	THURSDAY	10	15:30:00	16:20:00	\N
3414	3C2	\N	LT402	UCS421	L	APB	THURSDAY	11	16:20:00	17:10:00	\N
3388	3C2	\N	LT402	UCS503	L	VJY	FRIDAY	1	08:00:00	08:50:00	\N
3389	3C2	\N	LT402	UCS615	L	ANP	FRIDAY	2	08:50:00	09:40:00	\N
3390	3C2	\N	LT402	UCS510	L	MJU	FRIDAY	3	09:40:00	10:30:00	\N
3391	3C2	\N	LT402	UML501	L	SKK	FRIDAY	4	10:30:00	11:20:00	\N
3432	3C3	\N	LT401	UML501	L	SKK	FRIDAY	5	11:20:00	12:10:00	\N
564	\N	1A4B	G141	UCB009	P	TA33	THURSDAY	1	08:00:00	09:40:00	\N
3449	\N	3C3A	L401	UCS553	P	KNP-RA	THURSDAY	3	09:40:00	11:20:00	\N
3450	\N	3C3B	L308	UML501	P	MHK	THURSDAY	3	09:40:00	11:20:00	\N
3443	3C3	\N	LT302	UCS421	L	\N	MONDAY	4	10:30:00	11:20:00	\N
3451	\N	3C3C	L408	UCS615	P	ALK-RA	THURSDAY	3	09:40:00	11:20:00	\N
3452	\N	3C3D	L409	UCS615	P	NIS	THURSDAY	3	09:40:00	11:20:00	\N
3453	3C3	\N	LT301	UCS531	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
3460	\N	3C3A	L009	UML501	P	ABK-RA	TUESDAY	3	09:40:00	11:20:00	\N
3461	\N	3C3B	L402	UCS553	P	JAB	TUESDAY	3	09:40:00	11:20:00	\N
3463	3C3	\N	LT301	UCS421	L	\N	TUESDAY	5	11:20:00	12:10:00	\N
3462	\N	3C3E	L308	UML501	P	AMR-RA	TUESDAY	3	09:40:00	11:20:00	\N
3478	\N	3C4A	L104	UCS503	P	NIT-RA	FRIDAY	3	09:40:00	11:20:00	\N
3435	\N	3C3D	L103	UCS553	P	KNP-RA	FRIDAY	8	13:50:00	15:30:00	\N
3436	\N	3C3E	L102	UCS553	P	CHC-RA	FRIDAY	8	13:50:00	15:30:00	\N
3465	\N	3C3C	L104	UCS503	P	ASH	TUESDAY	8	13:50:00	15:30:00	\N
3466	\N	3C3D	L105	UCS503	P	JEE-RA	TUESDAY	8	13:50:00	15:30:00	\N
3467	\N	3C3E	L430	UCS615	P	GAU-RA	TUESDAY	8	13:50:00	15:30:00	\N
3507	\N	3C4A	L312	UML501	P	AMR	TUESDAY	8	13:50:00	15:30:00	\N
3508	\N	3C4B	L102	UCS553	P	NRD-RA	TUESDAY	8	13:50:00	15:30:00	\N
3509	\N	3C4C	L009	UML501	P	ABK-RA	TUESDAY	8	13:50:00	15:30:00	\N
3510	\N	3C4E	L409	UCS615	P	MNV	TUESDAY	8	13:50:00	15:30:00	\N
3457	\N	3C3B	L408	UCS615	P	YAS	THURSDAY	10	15:30:00	17:10:00	\N
3495	3C4	\N	LT303	UCS421	L	\N	THURSDAY	3	09:40:00	10:30:00	\N
3458	\N	3C3C	L308	UML501	P	ARU-RA	THURSDAY	10	15:30:00	17:10:00	\N
3497	3C4	\N	LT301	UCS531	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
3459	\N	3C3E	L105	UCS503	P	TAG	THURSDAY	10	15:30:00	17:10:00	\N
3501	\N	3C4B	L009	UML501	P	\N	THURSDAY	10	15:30:00	17:10:00	\N
3503	3C4	\N	LT401	UCS421	L	\N	TUESDAY	3	09:40:00	10:30:00	\N
3502	\N	3C4D	L430	UCS615	P	NIS	THURSDAY	10	15:30:00	17:10:00	\N
3518	\N	3C4C	L104	UCS503	P	ASB	WEDNESDAY	10	15:30:00	17:10:00	\N
3519	\N	3C4D	L105	UCS503	P	RGB	WEDNESDAY	10	15:30:00	17:10:00	\N
3447	\N	3C3A	L008	UCS539	P	ROS	MONDAY	12	17:10:00	18:50:00	\N
3490	\N	3C4A	L010	UCS539	P	ROS	MONDAY	12	17:10:00	18:50:00	\N
3454	3C3	\N	LT301	UCS531	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
3498	3C4	\N	LT301	UCS531	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
3517	3C4	\N	LT403	UCS421	L	\N	WEDNESDAY	6	12:10:00	13:00:00	\N
3483	3C4	\N	LT401	UCS615	L	ANP	MONDAY	2	08:50:00	09:40:00	\N
3442	3C3	\N	LT302	UCS615	L	NIS	MONDAY	3	09:40:00	10:30:00	\N
3444	3C3	\N	LT302	UML501	L	SKK	MONDAY	5	11:20:00	12:10:00	\N
3445	3C3	\N	LT302	UCS503	L	TAG	MONDAY	6	12:10:00	13:00:00	\N
3504	3C4	\N	LT401	UCS510	L	MJU	TUESDAY	4	10:30:00	11:20:00	\N
3505	3C4	\N	LT401	UCS553	L	SAU	TUESDAY	5	11:20:00	12:10:00	\N
3464	3C3	\N	LT301	UCS615	L	NIS	TUESDAY	6	12:10:00	13:00:00	\N
3506	3C4	\N	LT401	UML501	L	MCL	TUESDAY	6	12:10:00	13:00:00	\N
3468	3C3	\N	LT302	UCS553	L	JAB	TUESDAY	10	15:30:00	16:20:00	\N
3511	3C4	\N	LT402	UCS503	L	KML	TUESDAY	10	15:30:00	16:20:00	\N
3469	3C3	\N	LT302	UCS510	L	SHI	TUESDAY	11	16:20:00	17:10:00	\N
3512	3C4	\N	LT402	UCS615	L	ANP	TUESDAY	11	16:20:00	17:10:00	\N
3515	3C4	\N	LT403	UCS510	L	MJU	WEDNESDAY	4	10:30:00	11:20:00	\N
3516	3C4	\N	LT403	UML501	L	MCL	WEDNESDAY	5	11:20:00	12:10:00	\N
3471	3C3	\N	LT401	UCS553	L	JAB	WEDNESDAY	7	13:00:00	13:50:00	\N
3472	3C3	\N	LT401	UCS503	L	TAG	WEDNESDAY	8	13:50:00	14:40:00	\N
3473	3C3	\N	LT401	UML501	L	SKK	WEDNESDAY	9	14:40:00	15:30:00	\N
3474	3C3	\N	LT401	UCS510	L	SHI	WEDNESDAY	10	15:30:00	16:20:00	\N
3475	3C3	\N	LP101	UCS539	L	ROS	WEDNESDAY	12	17:10:00	18:00:00	\N
3520	3C4	\N	LP101	UCS539	L	ROS	WEDNESDAY	12	17:10:00	18:00:00	\N
3455	3C3	\N	LT401	UCS503	L	TAG	THURSDAY	8	13:50:00	14:40:00	\N
3499	3C4	\N	LT402	UML501	L	MCL	THURSDAY	8	13:50:00	14:40:00	\N
3456	3C3	\N	LT401	UCS510	L	SHI	THURSDAY	9	14:40:00	15:30:00	\N
3500	3C4	\N	LT402	UCS553	L	SAU	THURSDAY	9	14:40:00	15:30:00	\N
3476	3C4	\N	LT401	UCS553	L	SAU	FRIDAY	1	08:00:00	08:50:00	\N
3477	3C4	\N	LT401	UCS503	L	KML	FRIDAY	2	08:50:00	09:40:00	\N
3437	3C3	\N	LT303	UCS553	L	JAB	FRIDAY	10	15:30:00	16:20:00	\N
3438	3C3	\N	LT303	UCS615	L	NIS	FRIDAY	11	16:20:00	17:10:00	\N
565	\N	1A4C	G253A	UCB009	P	TA44	THURSDAY	1	08:00:00	09:40:00	\N
3524	\N	3C5C	L102	UCS553	P	SHM-RA	FRIDAY	3	09:40:00	11:20:00	\N
3527	3C5	\N	L207	UMC513	L	\N	FRIDAY	8	13:50:00	14:40:00	\N
3558	\N	3C5A	L402	UCS553	P	KAK-RA	WEDNESDAY	3	09:40:00	11:20:00	\N
3529	3C5	\N	LT401	UCS553	L	\N	FRIDAY	11	16:20:00	17:10:00	\N
3535	3C5	\N	LT303	UCS553	L	\N	MONDAY	3	09:40:00	10:30:00	\N
3559	\N	3C5B	L408	UCS615	P	MNS	WEDNESDAY	3	09:40:00	11:20:00	\N
3560	\N	3C5C	L308	UML501	P	RTA-RA	WEDNESDAY	3	09:40:00	11:20:00	\N
3542	3C5	\N	LT302	UCS531	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
3561	\N	3C5E	L409	UCS615	P	KPR	WEDNESDAY	3	09:40:00	11:20:00	\N
3569	\N	3C6D	L313	UML501	P	MCL	FRIDAY	3	09:40:00	11:20:00	\N
3575	\N	3C6C	L430	UCS615	P	GAU-RA	MONDAY	3	09:40:00	11:20:00	\N
3576	\N	3C6D	L401	UCS553	P	SUR	MONDAY	3	09:40:00	11:20:00	\N
3577	\N	3C6E	L402	UCS553	P	DEG-RA	MONDAY	3	09:40:00	11:20:00	\N
3552	3C5	\N	LT302	UCS553	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
3585	\N	3C6A	L501	UCS503	P	ABH-RA	THURSDAY	3	09:40:00	11:20:00	\N
3586	\N	3C6B	L307	UML501	P	ARU-RA	THURSDAY	3	09:40:00	11:20:00	\N
3587	\N	3C6C	L313	UML501	P	AMR	THURSDAY	3	09:40:00	11:20:00	\N
3538	\N	3C5A	L501	UCS503	P	RGB	MONDAY	8	13:50:00	15:30:00	\N
3553	\N	3C5A	L408	UCS615	P	ANP	TUESDAY	8	13:50:00	15:30:00	\N
3554	\N	3C5B	L501	UCS503	P	DAM-RA	TUESDAY	8	13:50:00	15:30:00	\N
3546	\N	3C5E	L102	UCS553	P	KNP-RA	THURSDAY	10	15:30:00	17:10:00	\N
3565	\N	3C5D	L307	UML501	P	SND-RA	WEDNESDAY	10	15:30:00	17:10:00	\N
3592	\N	3C6E	L501	UCS503	P	VJY	THURSDAY	10	15:30:00	17:10:00	\N
3606	\N	3C6A	L312	UML501	P	AMR	WEDNESDAY	10	15:30:00	17:10:00	\N
3540	\N	3C5A	L011	UCS539	P	ROS	MONDAY	12	17:10:00	18:50:00	\N
3582	\N	3C6A	L003	UCS539	P	ROS	MONDAY	12	17:10:00	18:50:00	\N
3543	3C5	\N	LT302	UCS531	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
3589	3C6	\N	LT302	UCS531	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
3588	3C6	\N	LT302	UCS531	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
3574	3C6	\N	LT403	UCS503	L	ASB	MONDAY	2	08:50:00	09:40:00	\N
3536	3C5	\N	LT303	UCS421	L	DBD	MONDAY	4	10:30:00	11:20:00	\N
3578	3C6	\N	LP105	UCS553	L	SUR	MONDAY	7	13:00:00	13:50:00	\N
3579	3C6	\N	LP105	UML501	L	AMR	MONDAY	8	13:50:00	14:40:00	\N
3580	3C6	\N	LP105	UCS615	L	KPR	MONDAY	9	14:40:00	15:30:00	\N
3549	3C5	\N	LT302	UCS615	L	NIS	TUESDAY	3	09:40:00	10:30:00	\N
3550	3C5	\N	LT302	UCS510	L	AAS	TUESDAY	4	10:30:00	11:20:00	\N
3599	3C6	\N	LT403	UCS510	L	YAD	TUESDAY	4	10:30:00	11:20:00	\N
3551	3C5	\N	LT302	UML501	L	MCL	TUESDAY	5	11:20:00	12:10:00	\N
3600	3C6	\N	LT403	UCS421	L	DBD	TUESDAY	5	11:20:00	12:10:00	\N
3601	3C6	\N	LT403	UCS553	L	SUR	TUESDAY	6	12:10:00	13:00:00	\N
3555	3C5	\N	LT401	UCS421	L	DBD	TUESDAY	10	15:30:00	16:20:00	\N
3556	3C5	\N	LT401	UCS503	L	VJY	TUESDAY	11	16:20:00	17:10:00	\N
3562	3C5	\N	LT403	UML501	L	MCL	WEDNESDAY	7	13:00:00	13:50:00	\N
3603	3C6	\N	LP104	UCS510	L	YAD	WEDNESDAY	7	13:00:00	13:50:00	\N
3563	3C5	\N	LT403	UCS503	L	VJY	WEDNESDAY	8	13:50:00	14:40:00	\N
3604	3C6	\N	LP104	UML501	L	AMR	WEDNESDAY	8	13:50:00	14:40:00	\N
3564	3C5	\N	LT403	UCS510	L	AAS	WEDNESDAY	9	14:40:00	15:30:00	\N
3566	3C5	\N	LP101	UCS539	L	ROS	WEDNESDAY	12	17:10:00	18:00:00	\N
3541	3C5	\N	LT302	UCS510	L	AAS	THURSDAY	4	10:30:00	11:20:00	\N
3544	3C5	\N	LP104	UCS503	L	VJY	THURSDAY	8	13:50:00	14:40:00	\N
3590	3C6	\N	LT403	UCS503	L	ASB	THURSDAY	8	13:50:00	14:40:00	\N
3545	3C5	\N	LP104	UCS615	L	NIS	THURSDAY	9	14:40:00	15:30:00	\N
3591	3C6	\N	LT403	UCS615	L	KPR	THURSDAY	9	14:40:00	15:30:00	\N
3567	3C6	\N	LT303	UCS503	L	ASB	FRIDAY	1	08:00:00	08:50:00	\N
3568	3C6	\N	LT303	UCS421	L	DBD	FRIDAY	2	08:50:00	09:40:00	\N
3525	3C5	\N	LT402	UCS421	L	DBD	FRIDAY	5	11:20:00	12:10:00	\N
3526	3C5	\N	LT402	UML501	L	MCL	FRIDAY	6	12:10:00	13:00:00	\N
3528	3C5	\N	LT401	UCS615	L	NIS	FRIDAY	10	15:30:00	16:20:00	\N
3571	3C6	\N	LT402	UML501	L	AMR	FRIDAY	10	15:30:00	16:20:00	\N
3572	3C6	\N	LT402	UCS553	L	SUR	FRIDAY	11	16:20:00	17:10:00	\N
566	\N	1A4D	L007	UES103	P	KVT	THURSDAY	1	08:00:00	09:40:00	\N
3614	\N	3C81A	L430	UCS615	P	KPR	FRIDAY	3	09:40:00	11:20:00	\N
3626	\N	3C7C	L312	UML501	P	RTS	MONDAY	3	09:40:00	11:20:00	\N
3650	\N	3C7B	L408	UCS615	P	ANP	TUESDAY	3	09:40:00	11:20:00	\N
3651	\N	3C7D	L409	UCS615	P	ALK-RA	TUESDAY	3	09:40:00	11:20:00	\N
3652	\N	3C7E	L313	UML501	P	HJS-RA	TUESDAY	3	09:40:00	11:20:00	\N
3659	\N	3C7D	L104	UCS503	P	KML	WEDNESDAY	3	09:40:00	11:20:00	\N
3660	\N	3C7E	L105	UCS503	P	NIT-RA	WEDNESDAY	3	09:40:00	11:20:00	\N
3617	\N	3C7A	L313	UML501	P	RTA-RA	FRIDAY	5	11:20:00	13:00:00	\N
3618	\N	3C7B	L501	UCS503	P	VJY	FRIDAY	5	11:20:00	13:00:00	\N
3619	\N	3C7C	L430	UCS615	P	YAS	FRIDAY	5	11:20:00	13:00:00	\N
3620	\N	3C7D	L102	UCS553	P	CHN	FRIDAY	5	11:20:00	13:00:00	\N
3663	\N	3C81A	L103	UCS553	P	SHM-RA	WEDNESDAY	5	11:20:00	13:00:00	\N
3641	3C7	\N	LT302	UCS531	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
3664	\N	3C81B	L009	UML501	P	SHK-RA	WEDNESDAY	5	11:20:00	13:00:00	\N
3682	\N	3Q1A	L312	UML501	P	MHK	FRIDAY	5	11:20:00	13:00:00	\N
3689	\N	3Q1A	L401	UCS553	P	NRD-RA	MONDAY	5	11:20:00	13:00:00	\N
3690	\N	3Q1C	L402	UCS553	P	DIM-RA	MONDAY	5	11:20:00	13:00:00	\N
3691	\N	3Q1D	L301	UCS420	P	AMY-RA	MONDAY	5	11:20:00	13:00:00	\N
3631	\N	3C81A	L104	UCS503	P	SKH-RA	MONDAY	8	13:50:00	15:30:00	\N
3632	\N	3C81B	L105	UCS503	P	JHS-RA	MONDAY	8	13:50:00	15:30:00	\N
3643	\N	3C7D	L308	UML501	P	APK-RA	THURSDAY	8	13:50:00	15:30:00	\N
3644	\N	3C7E	L401	UCS553	P	NIK-RA	THURSDAY	8	13:50:00	15:30:00	\N
3666	\N	3C81A	L009	UML501	P	SHK-RA	WEDNESDAY	8	13:50:00	15:30:00	\N
3667	\N	3C81B	L009	UCS615	P	ALK-RA	WEDNESDAY	8	13:50:00	15:30:00	\N
3607	\N	3C6B	L408	UCS615	P	YAS	WEDNESDAY	10	15:30:00	17:10:00	\N
3608	\N	3C6C	L501	UCS503	P	SOR	WEDNESDAY	10	15:30:00	17:10:00	\N
3609	\N	3C6D	L409	UCS615	P	KPR	WEDNESDAY	10	15:30:00	17:10:00	\N
3610	\N	3C6E	L308	UML501	P	AKN-RA	WEDNESDAY	10	15:30:00	17:10:00	\N
3622	\N	3C7A	L408	UCS615	P	PRK-RA	FRIDAY	10	15:30:00	17:10:00	\N
3623	\N	3C7E	L409	UCS615	P	ALK-RA	FRIDAY	10	15:30:00	17:10:00	\N
3645	\N	3C81B	L409	UCS553	P	CHC-RA	THURSDAY	10	15:30:00	17:10:00	\N
3670	\N	3C7A	L401	UCS553	P	SHM-RA	WEDNESDAY	10	15:30:00	17:10:00	\N
3671	\N	3C7B	L402	UCS553	P	KAK-RA	WEDNESDAY	10	15:30:00	17:10:00	\N
3672	\N	3C7C	L102	UCS553	P	JAB	WEDNESDAY	10	15:30:00	17:10:00	\N
3634	\N	3C7A	L003	UCS539	P	ROS	MONDAY	12	17:10:00	18:50:00	\N
3625	3C7	\N	LT102	UCS615	L	ABK	MONDAY	2	08:50:00	09:40:00	\N
3627	3C7	\N	LT102	UCS510	L	YAS	MONDAY	3	09:40:00	10:30:00	\N
3687	3Q1	\N	LT402	UCS421	L	SMR	MONDAY	3	09:40:00	10:30:00	\N
3628	3C7	\N	LT401	UCS421	L	APB	MONDAY	4	10:30:00	11:20:00	\N
3688	3Q1	\N	LT402	UCS503	L	TAG	MONDAY	4	10:30:00	11:20:00	\N
3629	3C7	\N	T105	UCS421	L	DSH	MONDAY	5	11:20:00	12:10:00	\N
3630	3C7	\N	T105	UCS510	L	GVR	MONDAY	6	12:10:00	13:00:00	\N
3648	3C7	\N	T106	UCS503	L	YAD	TUESDAY	1	08:00:00	08:50:00	\N
3649	3C7	\N	T106	UCS510	L	APB	TUESDAY	2	08:50:00	09:40:00	\N
3653	3C7	\N	T106	UML501	L	ASB	TUESDAY	7	13:00:00	13:50:00	\N
3654	3C7	\N	T106	UCS615	L	ABK	TUESDAY	8	13:50:00	14:40:00	\N
3655	3C7	\N	T106	UCS421	L	RKG	TUESDAY	9	14:40:00	15:30:00	\N
3656	3C7	\N	LT102	UCS553	L	MNK	TUESDAY	10	15:30:00	16:20:00	\N
3661	3C7	\N	LT102	USC503	L	ASB	WEDNESDAY	3	09:40:00	10:30:00	\N
3665	3C7	\N	T106	UCS553	L	SUR	WEDNESDAY	7	13:00:00	13:50:00	\N
3668	3C7	\N	T106	UCS503	L	SOR	WEDNESDAY	8	13:50:00	14:40:00	\N
3669	3C7	\N	T106	UCS510	L	ALK-RA	WEDNESDAY	9	14:40:00	15:30:00	\N
3673	3C7	\N	LT102	UCS553	L	MNK	WEDNESDAY	10	15:30:00	16:20:00	\N
3674	3C7	\N	LT401	UCS421	L	APB	WEDNESDAY	11	16:20:00	17:10:00	\N
3611	3C6	\N	LP101	UCS539	L	ROS	WEDNESDAY	12	17:10:00	18:00:00	\N
3675	3C7	\N	LP101	UCS539	L	ROS	WEDNESDAY	12	17:10:00	18:00:00	\N
3639	3C7	\N	T106	UCS503	L	MNK	THURSDAY	3	09:40:00	10:30:00	\N
3640	3C7	\N	T106	UCS615	L	RKG	THURSDAY	4	10:30:00	11:20:00	\N
3646	3C7	\N	T105	UCS553	L	SUR	THURSDAY	10	15:30:00	16:20:00	\N
3647	3C7	\N	T105	UML501	L	CHC-RA	THURSDAY	11	16:20:00	17:10:00	\N
3613	3C7	\N	T106	UCS421	L	YAD	FRIDAY	2	08:50:00	09:40:00	\N
3615	3C7	\N	T106	UML501	L	MHK	FRIDAY	3	09:40:00	10:30:00	\N
3680	3Q1	\N	LT401	UCS420	L	AMO	FRIDAY	3	09:40:00	10:30:00	\N
3616	3C7	\N	T106	UCS553	L	KPR	FRIDAY	4	10:30:00	11:20:00	\N
3681	3Q1	\N	LT401	UCS503	L	TAG	FRIDAY	4	10:30:00	11:20:00	\N
3683	3Q1	\N	LT401	UCS510	L	SHI	FRIDAY	8	13:50:00	14:40:00	\N
3684	3Q1	\N	LT401	UCS553	L	CHN	FRIDAY	9	14:40:00	15:30:00	\N
3635	\N	3C81A	L010	UCS539	P	ROS	MONDAY	12	17:10:00	18:50:00	\N
3642	3C7	\N	LT302	UCS531	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
3695	3Q1	\N	LT101	UCS002	L	\N	THURSDAY	1	08:00:00	08:50:00	\N
3696	3Q1	\N	LT101	UHU018	L	\N	THURSDAY	2	08:50:00	09:40:00	\N
567	\N	1A4E	L008	UES103	P	\N	THURSDAY	1	08:00:00	09:40:00	\N
3705	\N	3Q1A	L104	UCS503	P	RGB	TUESDAY	3	09:40:00	11:20:00	\N
3699	3Q1	\N	LT303	UCS531	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
3706	\N	3Q1B	L105	UCS503	P	SOR	TUESDAY	3	09:40:00	11:20:00	\N
3707	\N	3Q1D	L102	UCS553	P	CHN	TUESDAY	3	09:40:00	11:20:00	\N
3759	\N	3Q2B	L313	UML501	P	SKK	WEDNESDAY	3	09:40:00	11:20:00	\N
3760	\N	3Q2D	L301	UCS420	P	AMO	WEDNESDAY	3	09:40:00	11:20:00	\N
3770	\N	3Q3A	L312	UML501	P	ARN	FRIDAY	3	09:40:00	11:20:00	\N
3771	\N	3Q3C	L301	UCS420	P	JSC-RA	FRIDAY	3	09:40:00	11:20:00	\N
3777	\N	3Q3D	L501	UCS503	P	NDK-RA	MONDAY	3	09:40:00	11:20:00	\N
3726	\N	3Q2A	L104	UCS503	P	ASB	FRIDAY	5	11:20:00	13:00:00	\N
3727	\N	3Q2B	L105	UCS503	P	TAG	FRIDAY	5	11:20:00	13:00:00	\N
3718	3Q1	\N	LT101	UCS002	L	\N	WEDNESDAY	6	12:10:00	13:00:00	\N
3719	3Q1	\N	LT101	UHU018	L	\N	WEDNESDAY	7	13:00:00	13:50:00	\N
3728	\N	3Q2C	L308	UML501	P	AKS-RA	FRIDAY	5	11:20:00	13:00:00	\N
3729	\N	3Q2D	L307	UML501	P	SHW-RA	FRIDAY	5	11:20:00	13:00:00	\N
3730	\N	3Q2E	L301	UCS420	P	ANY-RA	FRIDAY	5	11:20:00	13:00:00	\N
3738	\N	3Q2A	L312	UML501	P	RKG	MONDAY	5	11:20:00	13:00:00	\N
3739	\N	3Q2B	L102	UCS553	P	JAB	MONDAY	5	11:20:00	13:00:00	\N
3692	\N	3Q1A	L301	UCS420	P	AMO	MONDAY	8	13:50:00	15:30:00	\N
3720	\N	3Q1E	L102	UCS553	P	CHN	WEDNESDAY	8	13:50:00	15:30:00	\N
3731	\N	3Q2B	L301	UCS420	P	AKN-RA	FRIDAY	8	13:50:00	15:30:00	\N
3746	\N	3Q2A	L102	UCS553	P	KAK-RA	THURSDAY	8	13:50:00	15:30:00	\N
3744	3Q2	\N	LT303	UCS531	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
3747	\N	3Q2C	L104	UCS503	P	SAN-RA	THURSDAY	8	13:50:00	15:30:00	\N
3748	\N	3Q2D	L105	UCS503	P	ABH-RA	THURSDAY	8	13:50:00	15:30:00	\N
3749	\N	3Q2E	L307	UML501	P	JBD	THURSDAY	8	13:50:00	15:30:00	\N
3761	\N	3Q2C	L301	UCS420	P	MMK	WEDNESDAY	8	13:50:00	15:30:00	\N
3762	\N	3Q2E	L501	UCS503	P	NIT-RA	WEDNESDAY	8	13:50:00	15:30:00	\N
3711	\N	3Q1C	L301	UCS420	P	JSC-RA	TUESDAY	10	15:30:00	17:10:00	\N
3694	\N	3Q1A	L004	UCS539	P	ROS	MONDAY	12	17:10:00	18:50:00	\N
3741	\N	3Q2A	L005	UCS539	P	ROS	MONDAY	12	17:10:00	18:50:00	\N
3700	3Q1	\N	LT303	UCS531	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
3745	3Q2	\N	LT303	UCS531	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
3773	3Q3	\N	LP103	UCS553	L	\N	FRIDAY	8	13:50:00	14:40:00	\N
3737	3Q2	\N	LT403	UCS510	L	AAS	MONDAY	4	10:30:00	11:20:00	\N
3703	3Q1	\N	LT402	UCS421	L	SMR	TUESDAY	1	08:00:00	08:50:00	\N
3704	3Q1	\N	LT402	UCS420	L	AMO	TUESDAY	2	08:50:00	09:40:00	\N
3708	3Q1	\N	LT401	UCS503	L	TAG	TUESDAY	7	13:00:00	13:50:00	\N
3753	3Q2	\N	LT403	UCS421	L	SMR	TUESDAY	7	13:00:00	13:50:00	\N
3709	3Q1	\N	LT401	UCS510	L	SHI	TUESDAY	8	13:50:00	14:40:00	\N
3754	3Q2	\N	LT403	UCS420	L	MMK	TUESDAY	8	13:50:00	14:40:00	\N
3710	3Q1	\N	LT401	UML501	L	JBD	TUESDAY	9	14:40:00	15:30:00	\N
3755	3Q2	\N	LT403	UCS510	L	AAS	TUESDAY	9	14:40:00	15:30:00	\N
3756	3Q2	\N	LT403	UML501	L	AA	TUESDAY	10	15:30:00	16:20:00	\N
3757	3Q2	\N	LT403	UCS503	L	RGB	TUESDAY	11	16:20:00	17:10:00	\N
3717	3Q1	\N	LT401	UML501	L	JBD	WEDNESDAY	4	10:30:00	11:20:00	\N
3763	3Q2	\N	LT403	UML501	L	AA	WEDNESDAY	10	15:30:00	16:20:00	\N
3764	3Q2	\N	LT403	UCS510	L	AAS	WEDNESDAY	11	16:20:00	17:10:00	\N
3721	3Q1	\N	LP101	UCS539	L	ROS	WEDNESDAY	12	17:10:00	18:00:00	\N
3765	3Q2	\N	LP101	UCS539	L	ROS	WEDNESDAY	12	17:10:00	18:00:00	\N
3697	3Q1	\N	LT401	UCS421	L	SMR	THURSDAY	3	09:40:00	10:30:00	\N
3742	3Q2	\N	LT403	UCS503	L	AA	THURSDAY	3	09:40:00	10:30:00	\N
3698	3Q1	\N	LT401	UML501	L	JBD	THURSDAY	4	10:30:00	11:20:00	\N
3743	3Q2	\N	LT403	UCS553	L	JAB	THURSDAY	4	10:30:00	11:20:00	\N
3701	3Q1	\N	LT401	UCS553	L	CHN	THURSDAY	10	15:30:00	16:20:00	\N
3750	3Q2	\N	LT403	UML501	L	RKG	THURSDAY	10	15:30:00	16:20:00	\N
3702	3Q1	\N	LT401	UCS510	L	SHI	THURSDAY	11	16:20:00	17:10:00	\N
3751	3Q2	\N	LT403	UCS421	L	SMR	THURSDAY	11	16:20:00	17:10:00	\N
3722	3Q2	\N	LT403	UCS503	L	RGB	FRIDAY	1	08:00:00	08:50:00	\N
3723	3Q2	\N	LT403	UCS421	L	SMR	FRIDAY	2	08:50:00	09:40:00	\N
3725	3Q2	\N	LT403	UCS553	L	JAB	FRIDAY	4	10:30:00	11:20:00	\N
3772	3Q3	\N	LP103	UCS503	L	KML	FRIDAY	7	13:00:00	13:50:00	\N
3774	3Q3	\N	LP103	UCS420	L	AMO	FRIDAY	9	14:40:00	15:30:00	\N
3775	3Q3	\N	LP103	UCS510	L	ABD	FRIDAY	10	15:30:00	16:20:00	\N
3776	3Q3	\N	LP103	UML501	L	AMR	FRIDAY	11	16:20:00	17:10:00	\N
1247	\N	1B5E	G317	UHU003	P	\N	WEDNESDAY	1	08:00:00	09:40:00	\N
3778	\N	3Q3E	L308	UML501	P	AMR-RA	MONDAY	3	09:40:00	11:20:00	\N
3787	3Q3	\N	LT303	UCS531	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
3783	\N	3Q3A	L301	UCS420	P	MMK	THURSDAY	3	09:40:00	11:20:00	\N
3784	\N	3Q3C	L102	UCS553	P	SAU	THURSDAY	3	09:40:00	11:20:00	\N
3785	\N	3Q3D	L402	UCS553	P	DEG-RA	THURSDAY	3	09:40:00	11:20:00	\N
3814	\N	3Q4A	L308	UML501	P	ARU-RA	TUESDAY	5	11:20:00	13:00:00	\N
3838	\N	3P1A	L313	UML501	P	SHK-RA	TUESDAY	5	11:20:00	13:00:00	\N
3801	3Q3	\N	LP104	UCS553	L	\N	TUESDAY	11	16:20:00	17:10:00	\N
3839	\N	3P1B	L307	UML501	P	\N	TUESDAY	5	11:20:00	13:00:00	\N
3840	\N	3P1C	L104	UCS503	P	KML	TUESDAY	5	11:20:00	13:00:00	\N
3804	3Q3	\N	LT303	UCS553	L	\N	WEDNESDAY	3	09:40:00	10:30:00	\N
3841	\N	3P1D	L312	UML501	P	KUA-RA	TUESDAY	5	11:20:00	13:00:00	\N
3796	\N	3Q3A	L401	UCS553	P	DIM-RA	TUESDAY	8	13:50:00	15:30:00	\N
3811	LEET	\N	L302	UCS531	L	\N	MONDAY	10	15:30:00	16:20:00	\N
3813	LEET	\N	\N	JS	L	\N	TUESDAY	2	08:50:00	09:40:00	\N
3816	3P1	\N	T106	UCS553	L	\N	FRIDAY	5	11:20:00	12:10:00	\N
3817	3P1	\N	T106	UCS421	L	\N	FRIDAY	6	12:10:00	13:00:00	\N
3818	3P1	\N	T106	UML501	L	\N	FRIDAY	8	13:50:00	14:40:00	\N
3819	3P1	\N	T106	UCS420	L	\N	FRIDAY	9	14:40:00	15:30:00	\N
3824	3P1	\N	T106	UCS510	L	\N	MONDAY	5	11:20:00	12:10:00	\N
3825	3P1	\N	T106	UCS420	L	\N	MONDAY	6	12:10:00	13:00:00	\N
3826	3P1	\N	T106	UML501	L	\N	MONDAY	8	13:50:00	14:40:00	\N
3827	3P1	\N	T106	UCS503	L	\N	MONDAY	9	14:40:00	15:30:00	\N
3830	3P1	\N	LT301	UCS421	L	\N	THURSDAY	4	10:30:00	11:20:00	\N
3831	3P1	\N	LT303	UCS531	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
3836	3P1	\N	LT303	UCS421	L	\N	TUESDAY	3	09:40:00	10:30:00	\N
3837	3P1	\N	LT303	UCS553	L	\N	TUESDAY	4	10:30:00	11:20:00	\N
3845	3P1	\N	T106	UCS503	L	\N	TUESDAY	10	15:30:00	16:20:00	\N
3846	3P1	\N	T106	UCS510	L	\N	TUESDAY	11	16:20:00	17:10:00	\N
3847	3P1	\N	T106	UCS503	L	\N	WEDNESDAY	1	08:00:00	08:50:00	\N
3848	3P1	\N	T106	UCS510	L	\N	WEDNESDAY	2	08:50:00	09:40:00	\N
3851	3P1	\N	T106	UCS553	L	\N	WEDNESDAY	10	15:30:00	16:20:00	\N
3852	3P1	\N	T106	UML501	L	\N	WEDNESDAY	11	16:20:00	17:10:00	\N
3853	3P1	\N	LP101	UCS539	L	\N	WEDNESDAY	12	17:10:00	18:00:00	\N
3857	\N	3F1B	F316	UEC502	T	AKS	FRIDAY	4	10:30:00	11:20:00	\N
3797	\N	3Q3B	L402	UCS553	P	DEG-RA	TUESDAY	8	13:50:00	15:30:00	\N
3798	\N	3Q3C	L313	UML501	P	MCL	TUESDAY	8	13:50:00	15:30:00	\N
3860	\N	3F1A	F310	UTA025	T	\N	FRIDAY	8	13:50:00	14:40:00	\N
3862	\N	3F1D	F303	UEC502	T	\N	FRIDAY	8	13:50:00	14:40:00	\N
3863	\N	3F1D	F303	UEC519	T	AM	FRIDAY	9	14:40:00	15:30:00	\N
3864	3F1	\N	\N	PK	L	\N	FRIDAY	9	14:40:00	15:30:00	\N
3859	3F1	\N	B309	UEC519	L	HSS	FRIDAY	6	12:10:00	13:00:00	\N
3779	3Q3	\N	LT403	UML501	L	AMR	MONDAY	5	11:20:00	12:10:00	\N
3780	3Q3	\N	LT403	UCS421	L	DBD	MONDAY	6	12:10:00	13:00:00	\N
3795	3Q3	\N	LP105	UCS421	L	DBD	TUESDAY	6	12:10:00	13:00:00	\N
3800	3Q3	\N	LP104	UCS420	L	AMO	TUESDAY	10	15:30:00	16:20:00	\N
3802	3Q3	\N	LT303	UCS510	L	ABD	WEDNESDAY	1	08:00:00	08:50:00	\N
3803	3Q3	\N	LT303	UCS503	L	KML	WEDNESDAY	2	08:50:00	09:40:00	\N
3805	3Q3	\N	LT303	UCS421	L	DBD	WEDNESDAY	4	10:30:00	11:20:00	\N
3808	3Q3	\N	LP101	UCS539	L	ROS	WEDNESDAY	12	17:10:00	18:00:00	\N
3789	3Q3	\N	LP105	UCS510	L	ABD	THURSDAY	8	13:50:00	14:40:00	\N
3790	3Q3	\N	LP105	UCS503	L	KML	THURSDAY	9	14:40:00	15:30:00	\N
3799	\N	3Q3D	L307	UML501	P	\N	TUESDAY	8	13:50:00	15:30:00	\N
3806	\N	3Q3B	L104	UCS503	P	SAN-RA	WEDNESDAY	8	13:50:00	15:30:00	\N
3815	\N	3Q4A	L401	UCS553	P	NIK-RA	WEDNESDAY	8	13:50:00	15:30:00	\N
3842	\N	3P1A	L103	UCS553	P	NIK-RA	TUESDAY	8	13:50:00	15:30:00	\N
3843	\N	3P1B	L301	UCS420	P	ANY-RA	TUESDAY	8	13:50:00	15:30:00	\N
3844	\N	3P1C	L308	UML501	P	AMR-RA	TUESDAY	8	13:50:00	15:30:00	\N
3850	\N	3P1D	L402	UCS553	P	\N	WEDNESDAY	8	13:50:00	15:30:00	\N
3791	\N	3Q3D	L301	UCS420	P	AMO	THURSDAY	10	15:30:00	17:10:00	\N
3807	\N	3Q3B	L301	UCS420	P	AMO	WEDNESDAY	10	15:30:00	17:10:00	\N
3809	\N	3Q4A	L104	UCS503	P	NIT-RA	FRIDAY	10	15:30:00	17:10:00	\N
3820	\N	3P1A	L301	UCS420	P	JSC-RA	FRIDAY	10	15:30:00	17:10:00	\N
3821	\N	3P1B	L501	UCS503	P	SAN-RA	FRIDAY	10	15:30:00	17:10:00	\N
3822	\N	3P1C	L102	UCS553	P	SHM-RA	FRIDAY	10	15:30:00	17:10:00	\N
3823	\N	3P1D	L105	UCS503	P	DAM-RA	FRIDAY	10	15:30:00	17:10:00	\N
3782	\N	3Q3A	L009	UCS539	P	ROS	MONDAY	12	17:10:00	18:50:00	\N
3829	\N	3P1A	L004	UCS539	P	ROS	MONDAY	12	17:10:00	18:50:00	\N
3788	3Q3	\N	LT303	UCS531	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
3832	3P1	\N	LT303	UCS531	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
3865	3F1	\N	C221	UEC521	L	\N	FRIDAY	10	15:30:00	16:20:00	\N
3867	\N	3F1B	F316	UEC519	T	\N	MONDAY	3	09:40:00	10:30:00	\N
3869	\N	3F1B	F316	UEC750	T	SUJ	MONDAY	4	10:30:00	11:20:00	\N
3876	\N	3F1A	B309	UEC523	P	\N	THURSDAY	1	08:00:00	09:40:00	\N
3866	\N	3F1A	C202	UEC513	P	GDS	MONDAY	3	09:40:00	11:20:00	\N
3868	\N	3F1D	B214	UEC519	P	AM	MONDAY	3	09:40:00	11:20:00	\N
3901	\N	3F1B	C202	UEC513	P	DG	WEDNESDAY	3	09:40:00	11:20:00	\N
3874	3F1	\N	C333	UEC520	L	\N	MONDAY	10	15:30:00	16:20:00	\N
3877	3F1	\N	\N	SMD	L	\N	THURSDAY	2	08:50:00	09:40:00	\N
3906	\N	3F1A	B214	UEC519	P	AKS	WEDNESDAY	5	11:20:00	13:00:00	\N
3907	\N	3F1B	C210	UEC512	P	HS	WEDNESDAY	5	11:20:00	13:00:00	\N
3880	3F1	\N	B305	UEC521	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
3908	\N	3F1C	C326	UEC502	P	LKB	WEDNESDAY	5	11:20:00	13:00:00	\N
3910	\N	3F1B	C326	UEC502	P	\N	WEDNESDAY	8	13:50:00	15:30:00	\N
3888	\N	3F1C	B309	UEC750	T	\N	TUESDAY	2	08:50:00	09:40:00	\N
3923	\N	3F2A	F203	UEC523	P	NJ	FRIDAY	8	13:50:00	15:30:00	\N
3929	\N	3F2A	C210	UEC512	P	HS	MONDAY	8	13:50:00	15:30:00	\N
3930	\N	3F2B	C221	UEC750	P	\N	MONDAY	8	13:50:00	15:30:00	\N
3931	\N	3F2C	B214	UEC519	P	SUS	MONDAY	8	13:50:00	15:30:00	\N
3937	\N	3F2A	C203	UEC502	P	RAA	THURSDAY	8	13:50:00	15:30:00	\N
3938	\N	3F2B	C210	UEC512	P	SKR	THURSDAY	8	13:50:00	15:30:00	\N
3900	\N	3F1A	F316	UEC519	T	SUS	WEDNESDAY	3	09:40:00	10:30:00	\N
3902	\N	3F1C	F309	UEC502	T	RVK	WEDNESDAY	3	09:40:00	10:30:00	\N
3903	\N	3F1A	F316	UEC750	T	SUJ	WEDNESDAY	4	10:30:00	11:20:00	\N
3904	\N	3F1C	F309	UEC519	T	\N	WEDNESDAY	4	10:30:00	11:20:00	\N
3905	\N	3F1D	F313	UEC750	T	RJS	WEDNESDAY	4	10:30:00	11:20:00	\N
3911	\N	3F1C	F309	UTA025	T	\N	WEDNESDAY	8	13:50:00	14:40:00	\N
3912	\N	3F1D	F309	UTA025	T	\N	WEDNESDAY	8	13:50:00	14:40:00	\N
3913	\N	3F1A	F316	UEC502	T	AKA	WEDNESDAY	9	14:40:00	15:30:00	\N
3939	\N	3F2C	C202	UEC513	P	HVR	THURSDAY	8	13:50:00	15:30:00	\N
3884	\N	3F1A	C203	UEC502	P	AKK	THURSDAY	10	15:30:00	17:10:00	\N
3917	\N	3F2A	F203	UEC502	T	\N	FRIDAY	1	08:00:00	08:50:00	\N
3885	\N	3F1B	C221	UEC750	P	SV	THURSDAY	10	15:30:00	17:10:00	\N
3886	\N	3F1C	C210	UEC512	P	KBS	THURSDAY	10	15:30:00	17:10:00	\N
3887	\N	3F1D	C202	UEC513	P	DN	THURSDAY	10	15:30:00	17:10:00	\N
3895	\N	3F1A	C210	UEC512	P	KBS	TUESDAY	10	15:30:00	17:10:00	\N
3896	\N	3F1B	B214	UEC519	P	SUS	TUESDAY	10	15:30:00	17:10:00	\N
3928	\N	3F2C	E302	UTA025	T	\N	MONDAY	5	11:20:00	12:10:00	\N
3932	\N	3F2A	F301	UTA025	T	\N	THURSDAY	2	08:50:00	09:40:00	\N
3933	\N	3F2B	F301	UTA025	T	\N	THURSDAY	2	08:50:00	09:40:00	\N
3934	\N	3F2C	F309	UEC750	T	SV	THURSDAY	3	09:40:00	10:30:00	\N
3935	3F2	\N	\N	NS	L	\N	THURSDAY	3	09:40:00	10:30:00	\N
3897	\N	3F1C	C202	UEC513	P	HVR	TUESDAY	10	15:30:00	17:10:00	\N
3898	\N	3F1D	C326	UEC502	P	RVK	TUESDAY	10	15:30:00	17:10:00	\N
3875	\N	3F1A	L002	UCS539	P	ROS	MONDAY	12	17:10:00	18:50:00	\N
3881	3F1	\N	B305	UEC521	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
3916	3F1	\N	ROS	UCS539	L	\N	WEDNESDAY	12	17:10:00	18:00:00	Second Week
3947	\N	3F2A	F303	UEC519	T	AM	TUESDAY	8	13:50:00	14:40:00	\N
3949	\N	3F2A	F303	UEC750	T	\N	TUESDAY	9	14:40:00	15:30:00	\N
3950	\N	3F2B	E303	UEC519	T	\N	TUESDAY	9	14:40:00	15:30:00	\N
3951	\N	3F2B	E301	UEC502	T	\N	TUESDAY	10	15:30:00	16:20:00	\N
3952	\N	3F2C	E308	UEC502	T	\N	TUESDAY	10	15:30:00	16:20:00	\N
3926	3F2	\N	F203	UEC519	L	SUS	MONDAY	4	10:30:00	11:20:00	\N
3870	3F1	\N	B309	UEC750	L	RJS	MONDAY	5	11:20:00	12:10:00	\N
3871	3F1	\N	B309	UEC512	L	HS	MONDAY	6	12:10:00	13:00:00	\N
3872	3F1	\N	B309	UEC502	L	RAA	MONDAY	8	13:50:00	14:40:00	\N
3873	3F1	\N	B309	UEC513	L	GDS	MONDAY	9	14:40:00	15:30:00	\N
3889	3F1	\N	B309	UEC523	L	SMD	TUESDAY	3	09:40:00	10:30:00	\N
3890	3F1	\N	B309	UEC523	L	SMD	TUESDAY	4	10:30:00	11:20:00	\N
3944	3F2	\N	F203	UEC512	L	KBS	TUESDAY	4	10:30:00	11:20:00	\N
3891	3F1	\N	B309	UEC512	L	HS	TUESDAY	5	11:20:00	12:10:00	\N
3945	3F2	\N	F203	UEC750	L	SV	TUESDAY	5	11:20:00	12:10:00	\N
3892	3F1	\N	B309	UEC519	L	HSS	TUESDAY	6	12:10:00	13:00:00	\N
3946	3F2	\N	F203	UEC513	L	DG	TUESDAY	6	12:10:00	13:00:00	\N
3893	3F1	\N	B309	UTA025	L	PK	TUESDAY	8	13:50:00	14:40:00	\N
3894	3F1	\N	B309	UEC502	L	RAA	TUESDAY	9	14:40:00	15:30:00	\N
3914	3F1	\N	B309	UEC519	L	HSS	WEDNESDAY	10	15:30:00	16:20:00	\N
3915	3F1	\N	B309	UEC750	L	RJS	WEDNESDAY	11	16:20:00	17:10:00	\N
3878	3F1	\N	B309	UEC513	L	GDS	THURSDAY	3	09:40:00	10:30:00	\N
3879	3F1	\N	B309	UEC502	L	RAA	THURSDAY	4	10:30:00	11:20:00	\N
3936	3F2	\N	F203	UEC512	L	KBS	THURSDAY	4	10:30:00	11:20:00	\N
3882	3F1	\N	B301	UEC750	L	RJS	THURSDAY	8	13:50:00	14:40:00	\N
3883	3F1	\N	B301	UEC512	L	HS	THURSDAY	9	14:40:00	15:30:00	\N
3940	3F2	\N	F203	UEC502	L	LKB	THURSDAY	10	15:30:00	16:20:00	\N
3941	3F2	\N	F203	UEC513	L	DG	THURSDAY	11	16:20:00	17:10:00	\N
3918	3F2	\N	F203	UTA025	L	PK	FRIDAY	2	08:50:00	09:40:00	\N
3919	3F2	\N	F203	UEC750	L	SV	FRIDAY	3	09:40:00	10:30:00	\N
3920	3F2	\N	F203	UEC519	L	SUS	FRIDAY	4	10:30:00	11:20:00	\N
3953	\N	3F2B	E301	UEC750	T	RJS	TUESDAY	11	16:20:00	17:10:00	\N
3954	\N	3F2C	E308	UEC519	T	AM	TUESDAY	11	16:20:00	17:10:00	\N
634	\N	1A5A	B105	UES013	P	\N	THURSDAY	1	08:00:00	09:40:00	First Week
3977	\N	3F3A	C221	UEC750	P	\N	MONDAY	3	09:40:00	11:20:00	\N
3978	\N	3F3B	C326	UEC502	P	\N	MONDAY	3	09:40:00	11:20:00	\N
3979	\N	3F3C	C210	UEC512	P	HS	MONDAY	3	09:40:00	11:20:00	\N
3959	3F2	\N	F203	UEC523	L	\N	WEDNESDAY	8	13:50:00	14:40:00	\N
3960	3F2	\N	\N	NJ	L	\N	WEDNESDAY	9	14:40:00	15:30:00	\N
4025	\N	3S1A	C217	UEE508	P	SAH	MONDAY	3	09:40:00	11:20:00	\N
3996	\N	3F3A	B214	UEC519	P	SUS	TUESDAY	5	11:20:00	13:00:00	\N
3997	\N	3F3B	C210	UEC512	P	SKR	TUESDAY	5	11:20:00	13:00:00	\N
3998	\N	3F3C	C221	UEC750	P	RJS	TUESDAY	5	11:20:00	13:00:00	\N
4008	\N	3F3C	C202	UEC513	P	DN	WEDNESDAY	5	11:20:00	13:00:00	\N
3969	\N	3F3A	F312	UTA025	T	\N	FRIDAY	8	13:50:00	14:40:00	\N
3970	\N	3F3B	F312	UTA025	T	\N	FRIDAY	8	13:50:00	14:40:00	\N
3972	3F3	\N	\N	SCB	L	\N	FRIDAY	9	14:40:00	15:30:00	\N
3973	3F3	\N	F201	UEC523	L	\N	FRIDAY	10	15:30:00	16:20:00	\N
3974	3F3	\N	\N	SMD	L	\N	FRIDAY	11	16:20:00	17:10:00	\N
3975	\N	3F3C	B107	UTA025	T	\N	MONDAY	1	08:00:00	08:50:00	\N
3976	3F3	\N	\N	SCB	L	\N	MONDAY	2	08:50:00	09:40:00	\N
4030	\N	3S1A	C113	UEE512	P	MKS	MONDAY	5	11:20:00	13:00:00	\N
4031	\N	3S1B	H223	ULC601	P	TA15	MONDAY	5	11:20:00	13:00:00	\N
3983	3F3	\N	\N	NJ	L	\N	MONDAY	9	14:40:00	15:30:00	\N
3984	\N	3F3A	F313	UEC519	T	\N	THURSDAY	2	08:50:00	09:40:00	\N
4032	\N	3S1C	H220	ULC601	P	TA4	MONDAY	5	11:20:00	13:00:00	\N
4033	\N	3S1D	C217	UEE508	P	SAH	MONDAY	5	11:20:00	13:00:00	\N
3987	\N	3F3C	F316	UEC750	T	\N	THURSDAY	9	14:40:00	15:30:00	\N
3989	\N	3F3B	F316	UEC519	T	HSS	THURSDAY	10	15:30:00	16:20:00	\N
3991	\N	3F3B	F316	UEC750	T	\N	THURSDAY	11	16:20:00	17:10:00	\N
3993	\N	3F3B	F316	UEC502	T	\N	TUESDAY	2	08:50:00	09:40:00	\N
3971	\N	3F3C	C326	UEC502	P	LKB	FRIDAY	8	13:50:00	15:30:00	\N
3982	\N	3F3A	F203	UEC523	P	\N	MONDAY	8	13:50:00	15:30:00	\N
4010	\N	3F3B	C202	UEC513	P	HVR	WEDNESDAY	8	13:50:00	15:30:00	\N
3961	\N	3F2A	C221	UEC750	P	\N	WEDNESDAY	10	15:30:00	17:10:00	\N
4002	\N	3F3C	F203	UEC519	T	\N	TUESDAY	10	15:30:00	16:20:00	\N
3962	\N	3F2B	C202	UEC513	P	DN	WEDNESDAY	10	15:30:00	17:10:00	\N
3963	\N	3F2C	C326	UEC502	P	SNJ	WEDNESDAY	10	15:30:00	17:10:00	\N
3988	\N	3F3A	C326	UEC502	P	SNJ	THURSDAY	10	15:30:00	17:10:00	\N
3990	\N	3F3C	B214	UEC519	P	AM	THURSDAY	10	15:30:00	17:10:00	\N
4007	\N	3F3A	F313	UEC502	T	\N	WEDNESDAY	5	11:20:00	12:10:00	\N
4009	\N	3F3A	F313	UEC750	T	RJS	WEDNESDAY	6	12:10:00	13:00:00	\N
4013	\N	3F3C	F316	UEC502	T	\N	WEDNESDAY	11	16:20:00	17:10:00	\N
4001	\N	3F3B	C221	UEC750	P	SV	TUESDAY	10	15:30:00	17:10:00	\N
4018	\N	3S1B	E305	UEE508	T	SAH	FRIDAY	2	08:50:00	09:40:00	\N
4011	\N	3F3A	C210	UEC512	P	\N	WEDNESDAY	10	15:30:00	17:10:00	\N
4012	\N	3F3B	B214	UEC519	P	AKS	WEDNESDAY	10	15:30:00	17:10:00	\N
4036	\N	3S1A	C223	ULC501	P	TA9	MONDAY	10	15:30:00	17:10:00	\N
4023	3S1	\N	H220	ULC512	L	\N	FRIDAY	9	14:40:00	15:30:00	\N
4024	\N	3S1D	E307	UEE508	T	TA13	MONDAY	2	08:50:00	09:40:00	\N
4039	\N	3S1D	E303	UEE512	T	TA1	MONDAY	10	15:30:00	16:20:00	\N
3981	3F3	\N	F202	UEC513	L	DN	MONDAY	6	12:10:00	13:00:00	\N
4035	3S1	\N	B208	ULC502	L	ADG	MONDAY	9	14:40:00	15:30:00	\N
3994	3F3	\N	F202	UEC512	L	SKR	TUESDAY	3	09:40:00	10:30:00	\N
3995	3F3	\N	F202	UEC513	L	DN	TUESDAY	4	10:30:00	11:20:00	\N
3999	3F3	\N	F203	UEC502	L	AKA	TUESDAY	8	13:50:00	14:40:00	\N
4000	3F3	\N	F203	UEC750	L	SUJ	TUESDAY	9	14:40:00	15:30:00	\N
4003	3F3	\N	F204	UEC502	L	AKA	WEDNESDAY	1	08:00:00	08:50:00	\N
4004	3F3	\N	F204	UEC750	L	SUJ	WEDNESDAY	2	08:50:00	09:40:00	\N
3955	3F2	\N	F203	UEC502	L	LKB	WEDNESDAY	3	09:40:00	10:30:00	\N
4005	3F3	\N	F204	UTA025	L	SCB	WEDNESDAY	3	09:40:00	10:30:00	\N
3956	3F2	\N	F203	UEC512	L	KBS	WEDNESDAY	4	10:30:00	11:20:00	\N
4006	3F3	\N	F204	UEC519	L	AM	WEDNESDAY	4	10:30:00	11:20:00	\N
3957	3F2	\N	F203	UEC519	L	SUS	WEDNESDAY	5	11:20:00	12:10:00	\N
3958	3F2	\N	F203	UEC750	L	SV	WEDNESDAY	6	12:10:00	13:00:00	\N
3964	3F2	\N	LT101	UCS539	L	ROS	WEDNESDAY	12	17:10:00	18:00:00	\N
4014	3F3	\N	LT101	UCS539	L	ROS	WEDNESDAY	12	17:10:00	18:00:00	\N
4040	3S1	\N	B301	ULC502	L	ADG	THURSDAY	1	08:00:00	08:50:00	\N
3985	3F3	\N	F203	UEC519	L	AM	THURSDAY	3	09:40:00	10:30:00	\N
4019	3S1	\N	B208	UEE508	L	SAH	FRIDAY	3	09:40:00	10:30:00	\N
3965	3F3	\N	F204	UEC502	L	AKA	FRIDAY	3	09:40:00	10:30:00	\N
4020	3S1	\N	B209	ULC512	L	RVK	FRIDAY	4	10:30:00	11:20:00	\N
3966	3F3	\N	F204	UEC512	L	SKR	FRIDAY	4	10:30:00	11:20:00	\N
4021	3S1	\N	B208	ULC601	L	SBH	FRIDAY	5	11:20:00	12:10:00	\N
3967	3F3	\N	F204	UEC519	L	AM	FRIDAY	5	11:20:00	12:10:00	\N
4022	3S1	\N	B208	ULC501	L	RVK	FRIDAY	6	12:10:00	13:00:00	\N
3968	3F3	\N	F204	UEC750	L	SUJ	FRIDAY	6	12:10:00	13:00:00	\N
4042	\N	3S1A	B208	UEE512	T	TA1	THURSDAY	3	09:40:00	10:30:00	\N
4053	\N	3S1A	H220	ULC502	P	ADG	TUESDAY	4	10:30:00	12:10:00	\N
4054	\N	3S1E	H223	ULC601	P	TA15	TUESDAY	4	10:30:00	12:10:00	\N
4081	\N	3E1A	D207	UEI601	P	GK	MONDAY	5	11:20:00	13:00:00	\N
4082	\N	3E1B	C220	UEI604	P	RPN	MONDAY	5	11:20:00	13:00:00	\N
4111	\N	3D1A	C223	ULC601	P	SKJ	FRIDAY	5	11:20:00	13:00:00	\N
4052	\N	3S1A	E308	UEE508	T	SAH	TUESDAY	3	09:40:00	10:30:00	\N
4112	\N	3D1B	D206B	ULC601	P	TA4	FRIDAY	5	11:20:00	13:00:00	\N
4113	\N	3D1C	C102	UEE510	P	PBK	FRIDAY	5	11:20:00	13:00:00	\N
4059	\N	3S1C	E303	UEE508	T	SAH	TUESDAY	10	15:30:00	16:20:00	\N
4061	\N	3S1E	E305	UEE512	T	TA1	TUESDAY	10	15:30:00	16:20:00	\N
4062	\N	3S1C	E305	UEE512	T	MKS	TUESDAY	11	16:20:00	17:10:00	\N
4063	\N	3S1B	E301	UEE512	T	TA1	WEDNESDAY	2	08:50:00	09:40:00	\N
4064	\N	3S1E	E303	UEE508	T	TA13	WEDNESDAY	2	08:50:00	09:40:00	\N
4125	\N	3D1A	RT LAB(H21	UEE451	P	\N	THURSDAY	5	11:20:00	13:00:00	\N
4093	\N	3E1B	C223	UEIXXX	P	AMT	THURSDAY	8	13:50:00	15:30:00	\N
4100	\N	3E1A	B213	UEI608	P	RA	TUESDAY	8	13:50:00	15:30:00	\N
4068	3S1	\N	B208	ULC512	L	\N	WEDNESDAY	8	13:50:00	14:40:00	\N
4101	\N	3E1B	C225	UEIXXX	P	NJS	TUESDAY	8	13:50:00	15:30:00	\N
4057	\N	3S1A	H223	ULC601	P	SBH	TUESDAY	10	15:30:00	17:10:00	\N
4058	\N	3S1B	C223	ULC501	P	TA9	TUESDAY	10	15:30:00	17:10:00	\N
4072	\N	3E1A	E303	UEI306	T	ABP	FRIDAY	2	08:50:00	09:40:00	\N
4073	\N	3E1B	E302	UEIXXX	T	NJS	FRIDAY	2	08:50:00	09:40:00	\N
4060	\N	3S1D	D206B	ULC502	P	ADG	TUESDAY	10	15:30:00	17:10:00	\N
4094	\N	3E1A	VL301	UTA025	P	MDS	THURSDAY	10	15:30:00	17:10:00	\N
4119	\N	3D1A	VL301	UTA025	P	DPM	MONDAY	10	15:30:00	17:10:00	\N
4120	\N	3D1C	B301	UTA025	P	\N	MONDAY	10	15:30:00	17:10:00	\N
635	\N	1A5A	H2210	UES013	P	TA12	THURSDAY	1	08:00:00	09:40:00	Second Week
4083	\N	3E1A	E306	UEI604	T	RPN	MONDAY	9	14:40:00	15:30:00	\N
4084	\N	3E1B	E304	UEI601	T	GK	MONDAY	9	14:40:00	15:30:00	\N
4087	\N	3E1A	E301	UEI601	T	GK	THURSDAY	2	08:50:00	09:40:00	\N
4089	\N	3E1B	F313	UEI306	T	ABP	THURSDAY	3	09:40:00	10:30:00	\N
4090	\N	3E1B	F313	UEI604	T	RPN	THURSDAY	4	10:30:00	11:20:00	\N
4092	\N	3E1A	E303	UEIXXX	T	NJS	THURSDAY	8	13:50:00	14:40:00	\N
4116	3D1	\N	E308	UEE514	L	\N	MONDAY	4	10:30:00	11:20:00	\N
4121	3D1	\N	\N	SCB	L	\N	MONDAY	11	16:20:00	17:10:00	\N
4126	3D1	\N	H219A	UEE514	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
4115	3D1	\N	E102	ULC601	L	SKJ	MONDAY	3	09:40:00	10:30:00	\N
4117	3D1	\N	E102	UEE504	L	MBK	MONDAY	5	11:20:00	12:10:00	\N
4118	3D1	\N	E102	UEI501	L	SG	MONDAY	6	12:10:00	13:00:00	\N
4085	3E1	\N	E102	UEI608	L	RA	MONDAY	10	15:30:00	16:20:00	\N
4086	3E1	\N	E102	UEIXXX	L	AMT	MONDAY	11	16:20:00	17:10:00	\N
4095	3E1	\N	E102	UEI604	L	RPN	TUESDAY	1	08:00:00	08:50:00	\N
4097	3E1	\N	E102	UEI608	L	RA	TUESDAY	3	09:40:00	10:30:00	\N
4098	3E1	\N	E102	UEIXXX	L	NJS	TUESDAY	4	10:30:00	11:20:00	\N
4099	3E1	\N	E102	UEI601	L	GK	TUESDAY	5	11:20:00	12:10:00	\N
4055	3S1	\N	B208	ULC303	L	ALK	TUESDAY	8	13:50:00	14:40:00	\N
4056	3S1	\N	B208	UEE508	L	SAH	TUESDAY	9	14:40:00	15:30:00	\N
4065	3S1	\N	B208	ULC501	L	RVK	WEDNESDAY	3	09:40:00	10:30:00	\N
4066	3S1	\N	B208	UEE512	L	MKS	WEDNESDAY	4	10:30:00	11:20:00	\N
4067	3S1	\N	B208	ULC601	L	SBH	WEDNESDAY	5	11:20:00	12:10:00	\N
4104	3E1	\N	E102	UEIXXX	L	AMT	WEDNESDAY	8	13:50:00	14:40:00	\N
4105	3E1	\N	E102	UEIXXX	L	NJS	WEDNESDAY	9	14:40:00	15:30:00	\N
4069	3S1	\N	B301	ULC303	L	ALK	WEDNESDAY	9	14:40:00	15:30:00	\N
4106	3E1	\N	E102	UEI306	L	ABP	WEDNESDAY	10	15:30:00	16:20:00	\N
4070	3S1	\N	B301	UEE508	L	SAH	WEDNESDAY	10	15:30:00	16:20:00	\N
4107	3E1	\N	E102	UEI604	L	RPN	WEDNESDAY	11	16:20:00	17:10:00	\N
4071	3S1	\N	B301	ULC502	L	ADG	WEDNESDAY	11	16:20:00	17:10:00	\N
4122	3D1	\N	E102	UTA025	L	DPM	THURSDAY	2	08:50:00	09:40:00	\N
4041	3S1	\N	B301	ULC303	L	ALK	THURSDAY	2	08:50:00	09:40:00	\N
4123	3D1	\N	E102	UEE504	L	MBK	THURSDAY	3	09:40:00	10:30:00	\N
4124	3D1	\N	E102	UEE410	L	MDL	THURSDAY	4	10:30:00	11:20:00	\N
4091	3E1	\N	E102	UTA025	L	MDS	THURSDAY	5	11:20:00	12:10:00	\N
4047	3S1	\N	B208	UEE512	L	MKS	THURSDAY	5	11:20:00	12:10:00	\N
4048	3S1	\N	B208	ULC501	L	RVK	THURSDAY	8	13:50:00	14:40:00	\N
4049	3S1	\N	B208	ULC601	L	SBH	THURSDAY	9	14:40:00	15:30:00	\N
4128	3D1	\N	E102	UEI501	L	SG	THURSDAY	10	15:30:00	16:20:00	\N
4050	3S1	\N	B208	UEE512	L	MKS	THURSDAY	10	15:30:00	16:20:00	\N
4051	3S1	\N	B209	ULC513	L	DND	THURSDAY	11	16:20:00	17:10:00	\N
4074	3E1	\N	E102	UEI601	L	GK	FRIDAY	3	09:40:00	10:30:00	\N
4075	3E1	\N	E102	UEI608	L	RA	FRIDAY	4	10:30:00	11:20:00	\N
4076	3E1	\N	E102	UEIXXX	L	NJS	FRIDAY	5	11:20:00	12:10:00	\N
4077	3E1	\N	E102	UEI604	L	RPN	FRIDAY	6	12:10:00	13:00:00	\N
4114	3D1	\N	E102	UEE410	L	MDL	FRIDAY	8	13:50:00	14:40:00	\N
4130	\N	3D1A	C217	UEI501	P	SG	TUESDAY	2	08:50:00	10:30:00	\N
4138	\N	3D1B	E102	UEI501	T	SG	TUESDAY	10	15:30:00	16:20:00	\N
4139	\N	3D1C	E102	UEI501	T	SG	TUESDAY	11	16:20:00	17:10:00	\N
4140	\N	3D1A	E102	UEI501	T	SG	WEDNESDAY	2	08:50:00	09:40:00	\N
4131	\N	3D1B	C102	UEE510	P	PBK	TUESDAY	2	08:50:00	10:30:00	\N
4142	3D1	\N	E308	UEE514	L	\N	WEDNESDAY	4	10:30:00	11:20:00	\N
4132	\N	3D1C	C113	UEE504	P	MBK	TUESDAY	2	08:50:00	10:30:00	\N
4182	\N	3O1B	C203	UEC502	P	AKK	TUESDAY	3	09:40:00	11:20:00	\N
4183	\N	3O1C	C202	UEC716	P	AUS	TUESDAY	3	09:40:00	11:20:00	\N
4184	\N	3O1D	C333	UNC503	P	SUR	TUESDAY	3	09:40:00	11:20:00	\N
4205	\N	3O2B	C202	UEC716	P	SUJ	FRIDAY	3	09:40:00	11:20:00	\N
4152	\N	3O1C	E205	UTA025	T	\N	FRIDAY	5	11:20:00	12:10:00	\N
4153	3O1	\N	C326	UEC716	L	\N	FRIDAY	5	11:20:00	12:10:00	\N
4154	3O1	\N	\N	AB	L	\N	FRIDAY	6	12:10:00	13:00:00	\N
4133	\N	3D1A	C223	UEE410	P	TA10	TUESDAY	4	10:30:00	12:10:00	\N
4134	\N	3D1B	C217	UEI510	P	SG	TUESDAY	4	10:30:00	12:10:00	\N
4157	3O1	\N	C326	UNC514	L	\N	FRIDAY	10	15:30:00	16:20:00	\N
4135	\N	3D1C	C323	UEE410	P	MDL	TUESDAY	4	10:30:00	12:10:00	\N
4161	\N	3O1A	C203	UEC502	P	RVK	MONDAY	5	11:20:00	13:00:00	\N
4167	3O1	\N	C221	UEC521	L	\N	MONDAY	10	15:30:00	16:20:00	\N
4162	\N	3O1C	C332	UNC501	P	ABH-RA	MONDAY	5	11:20:00	13:00:00	\N
4163	\N	3O1D	C326	UEC716	P	AUS	MONDAY	5	11:20:00	13:00:00	\N
4198	\N	3O1C	C203	UEC502	P	RAA	WEDNESDAY	5	11:20:00	13:00:00	\N
4164	\N	3O1A	C332	UNC501	P	ABH-RA	MONDAY	8	13:50:00	15:30:00	\N
4173	3O1	\N	B305	UEC521	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
4176	\N	3O1A	E205	UTA025	T	\N	THURSDAY	10	15:30:00	16:20:00	\N
4177	\N	3O1D	F303	UEC310	T	GTJ	THURSDAY	10	15:30:00	16:20:00	\N
4178	\N	3O1D	F303	UEC502	T	RAA	THURSDAY	11	16:20:00	17:10:00	\N
4179	3O1	\N	\N	AB	L	\N	THURSDAY	11	16:20:00	17:10:00	\N
4165	\N	3O1B	C326	UEC716	P	SUJ	MONDAY	8	13:50:00	15:30:00	\N
4181	\N	3O1A	F303	UEC502	T	SNJ	TUESDAY	3	09:40:00	10:30:00	\N
4185	\N	3O1A	F303	UEC310	T	\N	TUESDAY	4	10:30:00	11:20:00	\N
4166	\N	3O1D	C327	UNC501	P	ABN-RA	MONDAY	8	13:50:00	15:30:00	\N
4175	\N	3O1B	C333	UNC503	P	RU	THURSDAY	8	13:50:00	15:30:00	\N
4146	\N	3D1B	C323	UEE410	P	TA15	WEDNESDAY	9	14:40:00	16:20:00	\N
4190	\N	3O1B	F303	UEC502	T	AKA	TUESDAY	10	15:30:00	16:20:00	\N
4191	\N	3O1C	B309	UEC310	T	GTJ	TUESDAY	10	15:30:00	16:20:00	\N
4193	\N	3O1B	F303	UEC310	T	LKB	TUESDAY	11	16:20:00	17:10:00	\N
4194	\N	3O1C	B309	UEC502	T	RAA	TUESDAY	11	16:20:00	17:10:00	\N
4195	3O1	\N	C326	UNC514	L	\N	WEDNESDAY	1	08:00:00	08:50:00	\N
4147	\N	3D1C	C217	UEI510	P	SG	WEDNESDAY	9	14:40:00	16:20:00	\N
4137	\N	3D1A	C113	UEE504	P	MBK	TUESDAY	10	15:30:00	17:10:00	\N
4189	\N	3O1A	C333	UNC503	P	\N	TUESDAY	10	15:30:00	17:10:00	\N
4192	\N	3O1D	C203	UNC502	P	AKK	TUESDAY	10	15:30:00	17:10:00	\N
4201	\N	3O1A	B308	UEC523	P	SMD	WEDNESDAY	10	15:30:00	17:10:00	\N
4168	\N	3O1A	L002	UCS539	P	ROS	MONDAY	12	17:10:00	18:50:00	\N
4174	3O1	\N	B305	UEC521	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
1293	\N	1B6A	SHOP	UES102	P	\N	TUESDAY	1	08:00:00	09:40:00	Second Week
4212	\N	3O2C	F303	UEC310	T	PV	MONDAY	3	09:40:00	10:30:00	\N
4213	\N	3O2C	F303	UEC502	T	\N	MONDAY	4	10:30:00	11:20:00	\N
4202	3O1	\N	ROS	UCS539	L	\N	WEDNESDAY	12	17:10:00	18:00:00	Second Week
4160	3O1	\N	B308	UEC502	L	AKK	MONDAY	4	10:30:00	11:20:00	\N
4214	3O2	\N	B308	UEC523	L	CDM	MONDAY	5	11:20:00	12:10:00	\N
4215	3O2	\N	B308	UEC523	L	CDM	MONDAY	6	12:10:00	13:00:00	\N
4216	3O2	\N	B308	UNC501	L	MJS	MONDAY	8	13:50:00	14:40:00	\N
4180	3O1	\N	B305	UTA025	L	AB	TUESDAY	2	08:50:00	09:40:00	\N
4186	3O1	\N	B305	UNC501	L	DGS	TUESDAY	5	11:20:00	12:10:00	\N
4187	3O1	\N	B305	UEC716	L	AUS	TUESDAY	6	12:10:00	13:00:00	\N
4136	3D1	\N	E102	UEE504	L	MBK	TUESDAY	8	13:50:00	14:40:00	\N
4188	3O1	\N	B303	UEC310	L	LKB	TUESDAY	9	14:40:00	15:30:00	\N
4141	3D1	\N	E102	UEE510	L	PBK	WEDNESDAY	3	09:40:00	10:30:00	\N
4197	3O1	\N	B308	UEC502	L	AKK	WEDNESDAY	4	10:30:00	11:20:00	\N
4143	3D1	\N	E102	ULC601	L	SKJ	WEDNESDAY	5	11:20:00	12:10:00	\N
4144	3D1	\N	E102	UEI501	L	SG	WEDNESDAY	6	12:10:00	13:00:00	\N
4145	3D1	\N	E103	UEE410	L	MDL	WEDNESDAY	8	13:50:00	14:40:00	\N
4199	3O1	\N	B308	UNC501	L	DGS	WEDNESDAY	8	13:50:00	14:40:00	\N
4200	3O1	\N	B308	UNC503	L	SUR	WEDNESDAY	9	14:40:00	15:30:00	\N
4169	3O1	\N	B308	UEC523	L	CDM	THURSDAY	1	08:00:00	08:50:00	\N
4170	3O1	\N	B308	UEC523	L	CDM	THURSDAY	2	08:50:00	09:40:00	\N
4171	3O1	\N	B308	UEC310	L	LKB	THURSDAY	3	09:40:00	10:30:00	\N
4172	3O1	\N	B308	UEC502	L	AKK	THURSDAY	4	10:30:00	11:20:00	\N
4129	3D1	\N	E102	UEE510	L	PBK	THURSDAY	11	16:20:00	17:10:00	\N
4203	3O2	\N	B308	UNC501	L	MJS	FRIDAY	1	08:00:00	08:50:00	\N
4204	3O2	\N	B308	UNC503	L	DVG	FRIDAY	2	08:50:00	09:40:00	\N
4150	3O1	\N	B308	UNC501	L	DGS	FRIDAY	3	09:40:00	10:30:00	\N
4151	3O1	\N	B308	UEC310	L	LKB	FRIDAY	4	10:30:00	11:20:00	\N
4207	3O2	\N	B308	UEC502	L	RVK	FRIDAY	5	11:20:00	12:10:00	\N
4208	3O2	\N	B308	UEC310	L	GTJ	FRIDAY	6	12:10:00	13:00:00	\N
4155	3O1	\N	B308	UNC503	L	SUR	FRIDAY	8	13:50:00	14:40:00	\N
4156	3O1	\N	B308	UEC716	L	AUS	FRIDAY	9	14:40:00	15:30:00	\N
636	\N	1A5B	C201	UES013	P	\N	THURSDAY	1	08:00:00	09:40:00	First Week
4219	\N	3O2B	F303	UEC310	T	GTJ	THURSDAY	3	09:40:00	10:30:00	\N
4222	\N	3O2B	F303	UEC502	T	SNJ	THURSDAY	4	10:30:00	11:20:00	\N
4218	\N	3O2A	C326	UEC716	P	AUS	THURSDAY	3	09:40:00	11:20:00	\N
4220	\N	3O2C	C333	UNC503	P	DVG	THURSDAY	3	09:40:00	11:20:00	\N
4226	\N	3O2D	E101	UEC502	T	\N	THURSDAY	10	15:30:00	16:20:00	\N
4221	\N	3O2D	C202	UEC716	P	SUJ	THURSDAY	3	09:40:00	11:20:00	\N
4240	\N	3O2B	C332	UNC301	P	ABH-RA	WEDNESDAY	3	09:40:00	11:20:00	\N
4241	\N	3O2C	C326	UEC502	P	\N	WEDNESDAY	3	09:40:00	11:20:00	\N
4282	\N	3O3D	C326	UEC502	P	ST	TUESDAY	3	09:40:00	11:20:00	\N
4302	\N	3V1A	C333	UNC503	P	\N	FRIDAY	3	09:40:00	11:20:00	\N
4236	\N	3O2C	E205	UTA025	T	\N	TUESDAY	10	15:30:00	16:20:00	\N
4239	\N	3O2A	F303	UEC310	T	GTJ	WEDNESDAY	3	09:40:00	10:30:00	\N
4242	\N	3O2A	F303	UEC502	T	\N	WEDNESDAY	4	10:30:00	11:20:00	\N
4303	\N	3V1B	C334	UVD501	P	MA	FRIDAY	3	09:40:00	11:20:00	\N
4244	\N	3O2D	F303	UEC310	T	PV	WEDNESDAY	6	12:10:00	13:00:00	\N
4245	\N	3O2A	E205	UTA025	T	\N	WEDNESDAY	8	13:50:00	14:40:00	\N
4256	\N	3O3A	C303	UEC716	P	AUS	FRIDAY	5	11:20:00	13:00:00	\N
4258	\N	3O3C	C333	UNC503	P	RU	FRIDAY	5	11:20:00	13:00:00	\N
4253	3O3	\N	\N	SMD	L	\N	FRIDAY	2	08:50:00	09:40:00	\N
4232	\N	3O2A	C332	UNC501	P	MJS	TUESDAY	8	13:50:00	15:30:00	\N
4233	\N	3O2B	C203	UEC502	P	SNJ	TUESDAY	8	13:50:00	15:30:00	\N
4257	\N	3O3B	F303	UEC502	T	\N	FRIDAY	5	11:20:00	12:10:00	\N
4259	\N	3O3B	F303	UEC310	T	\N	FRIDAY	6	12:10:00	13:00:00	\N
4260	\N	3O3A	F315	UTA025	T	\N	FRIDAY	8	13:50:00	14:40:00	\N
4263	3O3	\N	\N	GPK	L	\N	FRIDAY	9	14:40:00	15:30:00	\N
4234	\N	3O2C	C326	UEC716	P	UKS	TUESDAY	8	13:50:00	15:30:00	\N
4235	\N	3O2D	C327	UNC501	P	ABH-RA	TUESDAY	8	13:50:00	15:30:00	\N
4246	\N	3O2C	C327	UNC501	P	MJS	WEDNESDAY	8	13:50:00	15:30:00	\N
4272	\N	3O3C	F310	UTA025	T	\N	MONDAY	8	13:50:00	14:40:00	\N
4273	3O3	\N	\N	NS	L	\N	MONDAY	9	14:40:00	15:30:00	\N
4277	\N	3O3C	B107	UEC502	T	\N	THURSDAY	3	09:40:00	10:30:00	\N
4278	\N	3O3C	B107	UEC310	T	\N	THURSDAY	4	10:30:00	11:20:00	\N
4247	\N	3O2D	C333	UNC503	P	RU	WEDNESDAY	8	13:50:00	15:30:00	\N
4261	\N	3O3C	C202	UEC716	P	UKS	FRIDAY	8	13:50:00	15:30:00	\N
4281	3O3	\N	B309	UNC501	L	\N	THURSDAY	11	16:20:00	17:10:00	\N
4262	\N	3O3D	C327	UNC501	P	KUA-RA	FRIDAY	8	13:50:00	15:30:00	\N
4270	\N	3O3A	C203	UEC502	P	LKB	MONDAY	8	13:50:00	15:30:00	\N
4285	3O3	\N	B308	UNC501	L	\N	TUESDAY	8	13:50:00	14:40:00	\N
4248	\N	3O2A	B305	HS	P	\N	WEDNESDAY	9	14:40:00	16:20:00	\N
4288	3O3	\N	C326	UNC514	L	\N	WEDNESDAY	1	08:00:00	08:50:00	\N
4225	\N	3O2A	C333	UNC503	P	\N	THURSDAY	10	15:30:00	17:10:00	\N
4287	\N	3O3A	B308	UEC523	P	NJ	TUESDAY	10	15:30:00	17:10:00	\N
4296	\N	3O3A	C333	UNC503	P	\N	WEDNESDAY	10	15:30:00	17:10:00	\N
4292	3O3	\N	B309	UNC501	L	\N	WEDNESDAY	6	12:10:00	13:00:00	\N
4293	\N	3O3A	F303	UEC502	T	AKK	WEDNESDAY	8	13:50:00	14:40:00	\N
4295	\N	3O3A	F303	UEC310	T	LKB	WEDNESDAY	9	14:40:00	15:30:00	\N
4298	\N	3O3D	F303	UEC502	T	AKK	WEDNESDAY	10	15:30:00	16:20:00	\N
4299	\N	3O3D	F303	UEC310	T	LKB	WEDNESDAY	11	16:20:00	17:10:00	\N
4297	\N	3O3B	C203	UEC502	P	RVK	WEDNESDAY	10	15:30:00	17:10:00	\N
4269	3O3	\N	B309	UEC310	L	PV	MONDAY	7	13:00:00	13:50:00	\N
4217	3O2	\N	B308	UTA025	L	HSP	MONDAY	9	14:40:00	15:30:00	\N
4227	3O2	\N	B308	UEC716	L	SUJ	TUESDAY	2	08:50:00	09:40:00	\N
4228	3O2	\N	B308	UNC503	L	DVG	TUESDAY	3	09:40:00	10:30:00	\N
4229	3O2	\N	B308	UEC310	L	GTJ	TUESDAY	4	10:30:00	11:20:00	\N
4230	3O2	\N	B308	UEC502	L	RVK	TUESDAY	5	11:20:00	12:10:00	\N
4283	3O3	\N	B301	UNC503	L	RU	TUESDAY	5	11:20:00	12:10:00	\N
4231	3O2	\N	B308	UNC501	L	MJS	TUESDAY	6	12:10:00	13:00:00	\N
4284	3O3	\N	B301	UEC310	L	PV	TUESDAY	6	12:10:00	13:00:00	\N
4286	3O3	\N	B308	UEC716	L	AUS	TUESDAY	9	14:40:00	15:30:00	\N
4289	3O3	\N	B309	UEC310	L	PV	WEDNESDAY	3	09:40:00	10:30:00	\N
4290	3O3	\N	B309	UEC502	L	SNJ	WEDNESDAY	4	10:30:00	11:20:00	\N
4243	3O2	\N	B308	UEC502	L	RVK	WEDNESDAY	5	11:20:00	12:10:00	\N
4291	3O3	\N	B309	UNC503	L	RU	WEDNESDAY	5	11:20:00	12:10:00	\N
4249	3O2	\N	B305	UEC716	L	SUJ	WEDNESDAY	10	15:30:00	16:20:00	\N
4250	3O2	\N	B305	UNC503	L	DVG	WEDNESDAY	11	16:20:00	17:10:00	\N
4223	3O2	\N	B308	UEC310	L	GTJ	THURSDAY	8	13:50:00	14:40:00	\N
4224	3O2	\N	B308	UEC716	L	SUJ	THURSDAY	9	14:40:00	15:30:00	\N
4279	3O3	\N	B309	UEC716	L	AUS	THURSDAY	9	14:40:00	15:30:00	\N
4280	3O3	\N	B309	UTA025	L	GPK	THURSDAY	10	15:30:00	16:20:00	\N
4301	3V1	\N	F204	UEC502	L	RAA	FRIDAY	2	08:50:00	09:40:00	\N
4254	3O3	\N	B309	UEC716	L	AUS	FRIDAY	3	09:40:00	10:30:00	\N
4237	\N	3O2C	\N	HS	P	\N	TUESDAY	11	16:20:00	18:00:00	\N
4251	3O2	\N	ROS	UCS539	L	\N	WEDNESDAY	12	17:10:00	18:00:00	Second Week
4300	3O3	\N	ROS	UCS539	L	\N	WEDNESDAY	12	17:10:00	18:00:00	Second Week
4305	\N	3V1A	B107	UEC867	T	RPN	FRIDAY	5	11:20:00	12:10:00	\N
4306	\N	3V1B	E301	UEC502	T	\N	FRIDAY	5	11:20:00	12:10:00	\N
4310	\N	3V1C	F204	UTA025	T	\N	FRIDAY	8	13:50:00	14:40:00	\N
4311	\N	3V1A	E301	UEC502	T	SNJ	FRIDAY	10	15:30:00	16:20:00	\N
4339	\N	3V1A	C203	UEC502	P	\N	WEDNESDAY	3	09:40:00	11:20:00	\N
4340	\N	3V1B	C333	UNC503	P	\N	WEDNESDAY	3	09:40:00	11:20:00	\N
4341	\N	3V1C	C221	UVD501	P	MA	WEDNESDAY	3	09:40:00	11:20:00	\N
4354	\N	3I1A	W123	UMT403	P	MDS	FRIDAY	3	09:40:00	11:20:00	\N
4318	\N	3V1B	E304	UEC867	T	RPN	MONDAY	8	13:50:00	14:40:00	\N
4355	\N	3I1B	W123	UMT403	P	MDS	FRIDAY	3	09:40:00	11:20:00	\N
4356	\N	3I1C	D202	UMT503	P	SNK	FRIDAY	3	09:40:00	11:20:00	\N
4308	\N	3V1A	C334	UVD501	P	MA	FRIDAY	8	13:50:00	15:30:00	\N
4325	3V1	\N	LT301	UCS531	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
4309	\N	3V1B	C203	UEC502	P	ST	FRIDAY	8	13:50:00	15:30:00	\N
4327	\N	3V1A	C221	UVD515	P	SP	THURSDAY	8	13:50:00	15:30:00	\N
4359	\N	3I1A	D202	UMT503	P	SNK	FRIDAY	8	13:50:00	15:30:00	\N
4360	\N	3I1B	D201	UMT504	P	RKD	FRIDAY	8	13:50:00	15:30:00	\N
4361	\N	3I1C	W123	UMT403	P	MDS	FRIDAY	8	13:50:00	15:30:00	\N
4334	\N	3V1A	F204	UTA025	T	\N	TUESDAY	10	15:30:00	16:20:00	\N
4335	\N	3V1C	E306	UEC867	T	RPN	TUESDAY	10	15:30:00	16:20:00	\N
4336	\N	3V1C	E306	UVD501	T	MA	TUESDAY	11	16:20:00	17:10:00	\N
4382	\N	3I1A	D201	UMT504	P	SVK	TUESDAY	8	13:50:00	15:30:00	\N
4383	\N	3I1B	D202	UMT503	P	SNK	TUESDAY	8	13:50:00	15:30:00	\N
4328	\N	3V1A	F204	UEC523	P	NJ	THURSDAY	10	15:30:00	17:10:00	\N
4344	\N	3V1B	E101	UVD501	T	MA	WEDNESDAY	8	13:50:00	14:40:00	\N
4363	\N	3I1C	L101	UTA024	P	AMK	FRIDAY	10	15:30:00	17:10:00	Second Week
4385	\N	3I1A	W121	UME511	P	DK	TUESDAY	10	15:30:00	17:10:00	\N
4347	\N	3V1A	E306	UVD501	T	MA	WEDNESDAY	11	16:20:00	17:10:00	\N
4348	\N	3V1C	B307	UEC502	T	RAA	WEDNESDAY	11	16:20:00	17:10:00	\N
4386	\N	3I1B	W121	UME511	P	DK	TUESDAY	10	15:30:00	17:10:00	\N
4353	3I1	\N	\N	APH	L	\N	FRIDAY	2	08:50:00	09:40:00	\N
4321	\N	3V1A	L002	UCS539	P	ROS	MONDAY	12	17:10:00	18:50:00	\N
4358	\N	3I1C	F309	UMT403	T	MDS	FRIDAY	6	12:10:00	13:00:00	\N
4365	3I1	\N	\N	DMG/SP	L	\N	MONDAY	2	08:50:00	09:40:00	\N
4366	\N	3I1A	F309	UME403	T	DKJ	MONDAY	3	09:40:00	10:30:00	\N
4367	\N	3I1B	F313	UMT504	T	SVS	MONDAY	3	09:40:00	10:30:00	\N
4368	\N	3I1A	F313	UMT504	T	RKD	MONDAY	4	10:30:00	11:20:00	\N
4369	\N	3I1B	F309	UME403	T	DKJ	MONDAY	4	10:30:00	11:20:00	\N
637	\N	1A5B	H222	UES013	P	TA13	THURSDAY	1	08:00:00	09:40:00	Second Week
4326	3V1	\N	LT301	UCS531	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
4362	\N	3I1C	L101	UTA024	P	SAS-RA	FRIDAY	10	15:30:00	17:10:00	First Week
4381	3I1	\N	F109	UTA024	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
4384	\N	3I1C	F311	UMT504	T	RKD	TUESDAY	9	14:40:00	15:30:00	\N
4315	3V1	\N	F204	UNC503	L	DGS	MONDAY	4	10:30:00	11:20:00	\N
4370	3I1	\N	F109	UME511	L	GTS	MONDAY	5	11:20:00	12:10:00	\N
4316	3V1	\N	F204	UEC502	L	RAA	MONDAY	5	11:20:00	12:10:00	\N
4371	3I1	\N	F109	UMT403	L	BJS	MONDAY	6	12:10:00	13:00:00	\N
4317	3V1	\N	F204	UEC867	L	RPN	MONDAY	6	12:10:00	13:00:00	\N
4372	3I1	\N	B303	UMT521	L	DMG	MONDAY	9	14:40:00	15:30:00	\N
4319	3V1	\N	F202	UVD515	L	SP	MONDAY	9	14:40:00	15:30:00	\N
4329	3V1	\N	F204	UEC523	L	NJ	TUESDAY	3	09:40:00	10:30:00	\N
4379	3I1	\N	D115	UTA025	L	APH	TUESDAY	4	10:30:00	11:20:00	\N
4330	3V1	\N	F204	UEC523	L	NJ	TUESDAY	4	10:30:00	11:20:00	\N
4380	3I1	\N	F109	UMT504	L	RKD	TUESDAY	5	11:20:00	12:10:00	\N
4331	3V1	\N	F204	UVD501	L	MA	TUESDAY	5	11:20:00	12:10:00	\N
4332	3V1	\N	F204	UEC610	L	AMK1	TUESDAY	6	12:10:00	13:00:00	\N
4337	3V1	\N	\N	VVG	L	MA	TUESDAY	11	16:20:00	17:10:00	\N
4338	3V1	\N	F203	UEC502	L	RAA	WEDNESDAY	2	08:50:00	09:40:00	\N
4388	3I1	\N	F109	UMT403	L	BJS	WEDNESDAY	3	09:40:00	10:30:00	\N
4389	3I1	\N	F109	UME511	L	GTS	WEDNESDAY	4	10:30:00	11:20:00	\N
4390	3I1	\N	F109	UMT504	L	RKD	WEDNESDAY	5	11:20:00	12:10:00	\N
4342	3V1	\N	F204	UEC610	L	AMK1	WEDNESDAY	5	11:20:00	12:10:00	\N
4343	3V1	\N	F204	UEC867	L	RPN	WEDNESDAY	6	12:10:00	13:00:00	\N
4391	3I1	\N	F109	UMT503	L	SNK	WEDNESDAY	9	14:40:00	15:30:00	\N
4345	3V1	\N	F204	UTA025	L	VVG	WEDNESDAY	9	14:40:00	15:30:00	\N
4346	3V1	\N	F204	UNC503	L	DGS	WEDNESDAY	10	15:30:00	16:20:00	\N
4349	3V1	\N	LT101	UCS539	L	ROS	WEDNESDAY	12	17:10:00	18:00:00	\N
4373	3I1	\N	F109	UMT503	L	SNK	THURSDAY	3	09:40:00	10:30:00	\N
4323	3V1	\N	F204	UNC503	L	DGS	THURSDAY	3	09:40:00	10:30:00	\N
4374	3I1	\N	F109	UME511	L	GTS	THURSDAY	4	10:30:00	11:20:00	\N
4324	3V1	\N	F204	UVD501	L	MA	THURSDAY	4	10:30:00	11:20:00	\N
4375	3I1	\N	F109	UMT403	L	BJS	THURSDAY	5	11:20:00	12:10:00	\N
4376	3I1	\N	B303	UMT521	L	DMG	THURSDAY	6	12:10:00	13:00:00	\N
4357	3I1	\N	F109	UMT503	L	SNK	FRIDAY	5	11:20:00	12:10:00	\N
4394	3I1	\N	\N	APH	L	\N	WEDNESDAY	11	16:20:00	17:10:00	\N
655	\N	1A5D	B105	UES013	P	\N	WEDNESDAY	1	08:00:00	09:40:00	First Week
4405	\N	3W1B	H214	UMT802	P	AKS	THURSDAY	3	09:40:00	11:20:00	\N
4420	\N	3W1C	H107	UML501	P	STG	TUESDAY	3	09:40:00	11:20:00	\N
4398	\N	3W1C	F309	UMT403	T	HLB	FRIDAY	5	11:20:00	12:10:00	\N
4400	3W1	\N	\N	AKM	L	\N	FRIDAY	11	16:20:00	17:10:00	\N
4421	\N	3W1D	H214	UMT802	P	SKH	TUESDAY	3	09:40:00	11:20:00	\N
4429	\N	3W1A	W123	UMT403	P	HLB	WEDNESDAY	3	09:40:00	11:20:00	\N
4430	\N	3W1B	W123	UMT403	P	HLB	WEDNESDAY	3	09:40:00	11:20:00	\N
4431	\N	3W1C	H214	UMT802	P	SKH	WEDNESDAY	3	09:40:00	11:20:00	\N
4406	\N	3W1D	F316	UME725	T	PKW	THURSDAY	3	09:40:00	10:30:00	\N
4407	\N	3W1C	F316	UME725	T	PKW	THURSDAY	4	10:30:00	11:20:00	\N
4449	\N	3H1A	H106	UME718	P	KL	MONDAY	5	11:20:00	13:00:00	\N
4450	\N	3H1B	H106	UME718	P	KL	MONDAY	5	11:20:00	13:00:00	\N
4416	3W1	\N	\N	DMC	L	\N	THURSDAY	11	16:20:00	17:10:00	\N
4418	\N	3W1A	F309	UMT403	T	MDS	TUESDAY	3	09:40:00	10:30:00	\N
4419	\N	3W1B	F316	UME725	T	SPP	TUESDAY	3	09:40:00	10:30:00	\N
4422	\N	3W1A	F316	UME725	T	SPP	TUESDAY	4	10:30:00	11:20:00	\N
4423	\N	3W1B	F309	UMT403	T	HLB	TUESDAY	4	10:30:00	11:20:00	\N
4410	\N	3W1C	W123	UMT403	P	HLB	THURSDAY	8	13:50:00	15:30:00	\N
4411	\N	3W1D	W123	UMT403	P	DKJ	THURSDAY	8	13:50:00	15:30:00	\N
4443	\N	3H1A	F309	UTA025	P	VS	FRIDAY	8	13:50:00	15:30:00	\N
4478	\N	3H1C	F309	UTA025	P	VS	TUESDAY	8	13:50:00	15:30:00	\N
4392	\N	3I1A	F309	UTA025	P	\N	WEDNESDAY	10	15:30:00	17:10:00	\N
4433	\N	3W1D	F309	UMT403	T	HLB	WEDNESDAY	5	11:20:00	12:10:00	\N
4393	\N	3I1C	D201	UMT504	P	RKD	WEDNESDAY	10	15:30:00	17:10:00	\N
4436	3W1	\N	\N	SPP/RS	L	\N	WEDNESDAY	11	16:20:00	17:10:00	\N
4439	\N	3H1C	F313	UME720	T	HPS	FRIDAY	2	08:50:00	09:40:00	\N
4399	\N	3W1A	F309	UTA025	P	\N	FRIDAY	10	15:30:00	17:10:00	\N
4412	\N	3W1A	H214	UMT802	P	AKS	THURSDAY	10	15:30:00	17:10:00	\N
4413	\N	3W1B	H107	UML501	P	STG	THURSDAY	10	15:30:00	17:10:00	\N
4444	3H1	\N	W121	UME511	L	\N	FRIDAY	8	13:50:00	14:40:00	\N
4414	\N	3W1C	F309	UTA025	P	\N	THURSDAY	10	15:30:00	17:10:00	\N
4415	\N	3W1D	F309	UTA025	P	\N	THURSDAY	10	15:30:00	17:10:00	\N
4451	\N	3H1C	F210	UME718	T	RPS	MONDAY	5	11:20:00	12:10:00	\N
4435	\N	3W1A	F108	URA521	P	\N	WEDNESDAY	10	15:30:00	17:10:00	\N
4454	3H1	\N	\N	RSJ/SP	L	\N	MONDAY	11	16:20:00	17:10:00	\N
4455	3H1	\N	LT101	UCS002	L	\N	THURSDAY	1	08:00:00	08:50:00	\N
4456	3H1	\N	LT101	UHU018	L	\N	THURSDAY	2	08:50:00	09:40:00	\N
4459	\N	3H1A	F314	UME718	T	KL	THURSDAY	5	11:20:00	12:10:00	\N
4460	\N	3H1B	F309	UME720	T	MDM	THURSDAY	5	11:20:00	12:10:00	\N
4461	\N	3H1C	F315	UME404	T	GB	THURSDAY	5	11:20:00	12:10:00	\N
4462	\N	3H1A	F309	UME720	T	MDM	THURSDAY	6	12:10:00	13:00:00	\N
4463	\N	3H1B	F314	UME718	T	KL	THURSDAY	6	12:10:00	13:00:00	\N
4466	\N	3H1B	F313	UME408	T	\N	THURSDAY	10	15:30:00	16:20:00	\N
4467	3H1	\N	\N	ABY	L	\N	THURSDAY	11	16:20:00	17:10:00	\N
4473	\N	3H1A	F210	UME404	T	GB	TUESDAY	5	11:20:00	12:10:00	\N
4474	\N	3H1C	F313	UME408	T	\N	TUESDAY	5	11:20:00	12:10:00	\N
4475	\N	3H1B	F210	UME404	T	GB	TUESDAY	6	12:10:00	13:00:00	\N
4476	3H1	\N	\N	ABY	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
4477	\N	3H1A	F210	UME408	T	\N	TUESDAY	8	13:50:00	14:40:00	\N
4448	3H1	\N	F107	UME633	L	RSJ	MONDAY	4	10:30:00	11:20:00	\N
4401	3W1	\N	F108	UME725	L	SPP	MONDAY	4	10:30:00	11:20:00	\N
4402	3W1	\N	F107	UML501	L	VPR	MONDAY	5	11:20:00	12:10:00	\N
4452	3H1	\N	F108	UME720	L	MDM	MONDAY	8	13:50:00	14:40:00	\N
4403	3W1	\N	F107	UMT802	L	AKS	MONDAY	8	13:50:00	14:40:00	\N
4404	3W1	\N	F107	URA521	L	SPP	MONDAY	9	14:40:00	15:30:00	\N
4471	3H1	\N	F107	UME404	L	GB	TUESDAY	3	09:40:00	10:30:00	\N
4472	3H1	\N	F107	UME511	L	SSD	TUESDAY	4	10:30:00	11:20:00	\N
4424	3W1	\N	F107	UMT403	L	HLB	TUESDAY	5	11:20:00	12:10:00	\N
4425	3W1	\N	F107	UMT802	L	AKS	TUESDAY	6	12:10:00	13:00:00	\N
4426	3W1	\N	F107	UME725	L	SPP	TUESDAY	9	14:40:00	15:30:00	\N
4427	3W1	\N	F108	URA521	L	SPP	WEDNESDAY	1	08:00:00	08:50:00	\N
4428	3W1	\N	F108	UME501	L	VPR	WEDNESDAY	2	08:50:00	09:40:00	\N
4434	3W1	\N	F108	UMT802	L	AKS	WEDNESDAY	9	14:40:00	15:30:00	\N
4457	3H1	\N	F107	UME408	L	PNK	THURSDAY	3	09:40:00	10:30:00	\N
4458	3H1	\N	F107	UME720	L	MDM	THURSDAY	4	10:30:00	11:20:00	\N
4408	3W1	\N	F107	UMT403	L	HLB	THURSDAY	5	11:20:00	12:10:00	\N
4464	3H1	\N	F107	UME718	L	KL	THURSDAY	8	13:50:00	14:40:00	\N
4465	3H1	\N	F107	UME511	L	SSD	THURSDAY	9	14:40:00	15:30:00	\N
4395	3W1	\N	F107	UME725	L	SPP	FRIDAY	2	08:50:00	09:40:00	\N
4440	3H1	\N	F108	UME404	L	GB	FRIDAY	3	09:40:00	10:30:00	\N
4396	3W1	\N	F107	UTA025	L	AKM	FRIDAY	3	09:40:00	10:30:00	\N
4441	3H1	\N	F108	UME718	L	KL	FRIDAY	4	10:30:00	11:20:00	\N
4397	3W1	\N	F107	UMT403	L	HLB	FRIDAY	4	10:30:00	11:20:00	\N
4442	3H1	\N	F107	UME720	L	MDM	FRIDAY	5	11:20:00	12:10:00	\N
1319	\N	1B7E	B109	UHU003	P	\N	FRIDAY	1	08:00:00	09:40:00	\N
4562	\N	4G1B	B213	UBT832	P	\N	TUESDAY	3	09:40:00	11:20:00	\N
4494	\N	3H2A	F108	UME633	P	\N	FRIDAY	8	13:50:00	15:30:00	\N
4523	\N	3H2C	F309	UTA025	P	\N	TUESDAY	8	13:50:00	15:30:00	\N
4535	\N	3H2A	H106	UME718	P	SKM	WEDNESDAY	8	13:50:00	15:30:00	\N
4504	\N	3H2A	F309	UTA025	P	\N	MONDAY	10	15:30:00	17:10:00	\N
4485	3H1	\N	LT101	UCS002	L	\N	WEDNESDAY	6	12:10:00	13:00:00	\N
4486	3H1	\N	LT101	UHU018	L	\N	WEDNESDAY	7	13:00:00	13:50:00	\N
4487	3H1	\N	F107	UTA024	L	\N	WEDNESDAY	9	14:40:00	15:30:00	\N
4488	3H1	\N	W121	UME511	L	\N	WEDNESDAY	10	15:30:00	16:20:00	\N
4489	\N	3H2A	F313	UME720	T	HPS	FRIDAY	1	08:00:00	08:50:00	\N
4526	\N	3H2A	L101	UTA024	P	KAS	TUESDAY	10	15:30:00	17:10:00	Second Week
4491	3H2	\N	W121	UME511	L	\N	FRIDAY	3	09:40:00	10:30:00	\N
4527	\N	3H2B	L101	UTA024	P	KAS	TUESDAY	10	15:30:00	17:10:00	First Week
4528	\N	3H2B	B216	UTA024	P	GDS	TUESDAY	10	15:30:00	17:10:00	Second Week
4495	3H2	\N	\N	AM/SPP	L	\N	FRIDAY	9	14:40:00	15:30:00	\N
4496	\N	3H2A	F210	UME718	T	SKM	MONDAY	3	09:40:00	10:30:00	\N
4499	\N	3H2A	F210	UME404	T	RKG	MONDAY	4	10:30:00	11:20:00	\N
4525	\N	3H2A	B216	UTA024	P	GDS	TUESDAY	10	15:30:00	17:10:00	First Week
4556	4G1	\N	F309	UBT837	L	\N	MONDAY	6	12:10:00	13:00:00	Second Week
4563	4G1	\N	F208	UBT844	L	\N	TUESDAY	5	11:20:00	12:10:00	Second Week
4505	3H2	\N	\N	HH	L	\N	MONDAY	11	16:20:00	17:10:00	\N
4561	4G1	\N	F208	UBT844	L	\N	THURSDAY	6	12:10:00	13:00:00	Second Week
4551	4G1	\N	F208	UBT844	L	\N	FRIDAY	5	11:20:00	12:10:00	Second Week
4509	\N	3H2B	F315	UME404	T	RKG	THURSDAY	6	12:10:00	13:00:00	\N
4512	\N	3H2B	F210	UME718	T	RPS	THURSDAY	10	15:30:00	16:20:00	\N
4513	\N	3H2C	F209	UME720	T	SSH	THURSDAY	10	15:30:00	16:20:00	\N
4514	\N	3H2B	F209	UME720	T	SSH	THURSDAY	11	16:20:00	17:10:00	\N
4515	\N	3H2C	F210	UME718	T	RPS	THURSDAY	11	16:20:00	17:10:00	\N
4518	3H2	\N	F108	UTA024	L	\N	TUESDAY	4	10:30:00	11:20:00	\N
4521	\N	3H2A	F313	UME408	T	\N	TUESDAY	8	13:50:00	14:40:00	\N
4522	\N	3H2B	F312	UME408	T	\N	TUESDAY	8	13:50:00	14:40:00	\N
4524	3H2	\N	\N	BJS	L	\N	TUESDAY	9	14:40:00	15:30:00	\N
4529	\N	3H2C	F316	UME408	T	\N	TUESDAY	10	15:30:00	16:20:00	\N
4530	3H2	\N	\N	RKG	L	\N	TUESDAY	11	16:20:00	17:10:00	\N
4531	3H2	\N	W121	UME511	L	\N	WEDNESDAY	1	08:00:00	08:50:00	\N
4537	\N	3H2C	F210	UME404	T	RKG	WEDNESDAY	9	14:40:00	15:30:00	\N
4550	4G1	\N	F302	UBT837	L	\N	FRIDAY	4	10:30:00	11:20:00	\N
4552	\N	4G1B	F302	UBT802	T	JM	FRIDAY	6	12:10:00	13:00:00	\N
4555	4G1	\N	F302	UBT832	L	\N	MONDAY	5	11:20:00	12:10:00	\N
4557	\N	4G1A	F302	UBT802	T	JM	THURSDAY	2	08:50:00	09:40:00	\N
4559	4G1	\N	F302	UBT832	L	\N	THURSDAY	4	10:30:00	11:20:00	\N
4501	3H2	\N	F108	UME511	L	DK	MONDAY	6	12:10:00	13:00:00	\N
4502	3H2	\N	F102	UME408	L	BJS	MONDAY	8	13:50:00	14:40:00	\N
4503	3H2	\N	F102	UME720	L	SSH	MONDAY	9	14:40:00	15:30:00	\N
4517	3H2	\N	F108	UTA025	L	VS	TUESDAY	3	09:40:00	10:30:00	\N
4519	3H2	\N	F108	UME404	L	RKG	TUESDAY	5	11:20:00	12:10:00	\N
4520	3H2	\N	F108	UME718	L	SKM	TUESDAY	6	12:10:00	13:00:00	\N
4479	3H1	\N	F107	UME408	L	PNK	TUESDAY	10	15:30:00	16:20:00	\N
4480	3H1	\N	F107	UME718	L	KL	TUESDAY	11	16:20:00	17:10:00	\N
4481	3H1	\N	F107	UME408	L	PNK	WEDNESDAY	2	08:50:00	09:40:00	\N
4482	3H1	\N	F107	UME404	L	GB	WEDNESDAY	3	09:40:00	10:30:00	\N
4532	3H2	\N	F108	UME511	L	DK	WEDNESDAY	3	09:40:00	10:30:00	\N
4483	3H1	\N	F107	UME633	L	RSJ	WEDNESDAY	4	10:30:00	11:20:00	\N
4533	3H2	\N	F108	UME718	L	SKM	WEDNESDAY	4	10:30:00	11:20:00	\N
4484	3H1	\N	F107	UME411	L	SSD	WEDNESDAY	5	11:20:00	12:10:00	\N
4534	3H2	\N	F108	UME404	L	RKG	WEDNESDAY	5	11:20:00	12:10:00	\N
4506	3H2	\N	F108	UME633	L	AM	THURSDAY	3	09:40:00	10:30:00	\N
4507	3H2	\N	F108	UME511	L	DK	THURSDAY	4	10:30:00	11:20:00	\N
4508	3H2	\N	F108	UME720	L	SSH	THURSDAY	5	11:20:00	12:10:00	\N
4510	3H2	\N	F108	UME404	L	RKG	THURSDAY	8	13:50:00	14:40:00	\N
4490	3H2	\N	F108	UME720	L	SSH	FRIDAY	2	08:50:00	09:40:00	\N
4492	3H2	\N	F108	UME633	L	AM	FRIDAY	5	11:20:00	12:10:00	\N
4493	3H2	\N	F108	UME408	L	BJS	FRIDAY	6	12:10:00	13:00:00	\N
4553	4G1	\N	F302	UBT802	L	JM	MONDAY	3	09:40:00	10:30:00	\N
4554	4G1	\N	F302	UBT610	L	MG	MONDAY	4	10:30:00	11:20:00	\N
4545	4J1	\N	E313	UBM603	L	SWT	TUESDAY	3	09:40:00	10:30:00	\N
4546	4J1	\N	E313	UBM603	L	SWT	TUESDAY	4	10:30:00	11:20:00	\N
4547	4J1	\N	E313	UBM702	L	SAH	TUESDAY	5	11:20:00	12:10:00	\N
4549	4J1	\N	E313	UBM701	L	JS	TUESDAY	10	15:30:00	16:20:00	\N
4565	4G1	\N	F302	UBT802	L	JM	WEDNESDAY	3	09:40:00	10:30:00	\N
4558	4G1	\N	F302	UBT610	L	MG	THURSDAY	3	09:40:00	10:30:00	\N
4542	4J1	\N	E313	UBM706	L	RCH	THURSDAY	4	10:30:00	11:20:00	\N
4543	4J1	\N	E313	UBM702	L	SAH	THURSDAY	5	11:20:00	12:10:00	\N
4560	4G1	\N	F302	UBT802	L	JM	THURSDAY	5	11:20:00	12:10:00	\N
4544	4J1	\N	E313	UBM701	L	JS	THURSDAY	6	12:10:00	13:00:00	\N
4538	4J1	\N	E313	UBM603	L	SWT	FRIDAY	2	08:50:00	09:40:00	\N
4539	4J1	\N	E313	UBM701	L	JS	FRIDAY	3	09:40:00	10:30:00	\N
4540	4J1	\N	E313	UBM706	L	RCH	FRIDAY	4	10:30:00	11:20:00	\N
4566	4G1	\N	F302	UBT832	L	\N	WEDNESDAY	4	10:30:00	11:20:00	\N
1351	\N	1B7A	B109	UHU003	P	\N	TUESDAY	1	08:00:00	09:40:00	\N
4576	\N	4R1A	L002	UCT732	P	SMG	MONDAY	3	09:40:00	11:20:00	\N
4577	\N	4R1C	E110	UHU049	P	\N	MONDAY	3	09:40:00	11:20:00	\N
4621	\N	4C1A	L106	UCS802	P	REG-RA	MONDAY	3	09:40:00	11:20:00	\N
4622	\N	4C1B	L107	UCS802	P	RSD-RA	MONDAY	3	09:40:00	11:20:00	\N
4574	4R1	\N	\N	ANS	L	\N	FRIDAY	9	14:40:00	15:30:00	\N
4578	\N	4R1B	E104	UHU047	T	RKS	MONDAY	4	10:30:00	11:20:00	\N
4579	4R1	\N	\N	ANS	L	\N	MONDAY	4	10:30:00	11:20:00	\N
4623	\N	4C1G	F304	UHU005	P	\N	MONDAY	3	09:40:00	11:20:00	\N
4632	\N	4C1E	F304	UHU005	P	\N	THURSDAY	3	09:40:00	11:20:00	\N
4584	\N	4R1C	E104	UHU047	T	RKS	MONDAY	9	14:40:00	15:30:00	\N
4585	4R1	\N	\N	LC27	L	\N	MONDAY	9	14:40:00	15:30:00	\N
4589	4R1	\N	\N	NAK	L	\N	MONDAY	11	16:20:00	17:10:00	\N
4641	\N	4C1G	L429	UCS802	P	NKA	TUESDAY	3	09:40:00	11:20:00	\N
4611	\N	4R1A	L209	UCT702	P	SMA	WEDNESDAY	5	11:20:00	13:00:00	\N
4612	\N	4R1B	L302	UCT701	P	ASH	WEDNESDAY	5	11:20:00	13:00:00	\N
4593	\N	4R1A	E110	UHU047	T	RKS	THURSDAY	8	13:50:00	14:40:00	\N
4594	\N	4R1C	L410	UCT723	T	NS	THURSDAY	8	13:50:00	14:40:00	\N
4595	4R1	\N	L410	UCT723	L	\N	THURSDAY	9	14:40:00	15:30:00	\N
4596	4R1	\N	L409	UCT723	L	\N	THURSDAY	10	15:30:00	16:20:00	\N
4613	\N	4R1C	L430	UCT723	P	NS	WEDNESDAY	5	11:20:00	13:00:00	\N
4573	\N	4R1A	E108	UHU049	P	\N	FRIDAY	8	13:50:00	15:30:00	\N
4582	\N	4R1A	E313	UHU048	P	\N	MONDAY	8	13:50:00	15:30:00	\N
4583	\N	4R1B	L107	UCT701	P	SMA	MONDAY	8	13:50:00	15:30:00	\N
4604	4R1	\N	\N	NAK	L	\N	TUESDAY	9	14:40:00	15:30:00	\N
4608	4R1	\N	\N	ANS	L	\N	TUESDAY	11	16:20:00	17:10:00	\N
4602	\N	4R1B	E313	UHU048	P	\N	TUESDAY	8	13:50:00	15:30:00	\N
4603	\N	4R1C	L302	UCT702	P	SMA	TUESDAY	8	13:50:00	15:30:00	\N
4615	4R1	\N	E106	UCT721	L	\N	WEDNESDAY	10	15:30:00	16:20:00	\N
4614	\N	4R1C	L002	UCT732	P	SMG	WEDNESDAY	8	13:50:00	15:30:00	\N
4620	4C1	\N	\N	LC16	L	\N	MONDAY	2	08:50:00	09:40:00	\N
4624	4C1	\N	\N	LC15	L	\N	MONDAY	4	10:30:00	11:20:00	\N
4635	\N	4C1Z	F304	UHU005	P	\N	THURSDAY	8	13:50:00	15:30:00	\N
4575	\N	4R1B	L002	UCT732	P	SMG	FRIDAY	10	15:30:00	17:10:00	\N
4629	4C1	\N	\N	LC22	L	\N	MONDAY	11	16:20:00	17:10:00	\N
4633	4C1	\N	\N	LC15	L	\N	THURSDAY	4	10:30:00	11:20:00	\N
4636	4C1	\N	\N	LC16	L	\N	THURSDAY	9	14:40:00	15:30:00	\N
4642	4C1	\N	LP106	UCS751	L	\N	TUESDAY	5	11:20:00	12:10:00	\N
4646	4C1	\N	\N	LC24	L	\N	TUESDAY	11	16:20:00	17:10:00	\N
4649	4C1	\N	\N	LC16	L	\N	WEDNESDAY	2	08:50:00	09:40:00	\N
4586	\N	4R1A	L501	UCT701	P	ASH	MONDAY	10	15:30:00	17:10:00	\N
4587	\N	4R1B	L105	UCT703	P	IC	MONDAY	10	15:30:00	17:10:00	\N
4653	4C1	\N	\N	LC15	L	\N	WEDNESDAY	9	14:40:00	15:30:00	\N
4581	4R1	\N	F201	UHU048	L	ANP	MONDAY	6	12:10:00	13:00:00	\N
4598	4R1	\N	E101	UHU047	L	RKS	TUESDAY	3	09:40:00	10:30:00	\N
4599	4R1	\N	E101	UHU049	L	ANS	TUESDAY	4	10:30:00	11:20:00	\N
4600	4R1	\N	E106	UCT703	L	IC	TUESDAY	5	11:20:00	12:10:00	\N
4601	4R1	\N	E106	UCT701	L	ASH	TUESDAY	6	12:10:00	13:00:00	\N
4610	4R1	\N	F207	UCT702	L	SMA	WEDNESDAY	4	10:30:00	11:20:00	\N
4567	4G1	\N	F302	UBT610	L	MG	WEDNESDAY	5	11:20:00	12:10:00	\N
4590	4R1	\N	E107	UCT732	L	SMG	THURSDAY	4	10:30:00	11:20:00	\N
4591	4R1	\N	E106	UCT703	L	IC	THURSDAY	5	11:20:00	12:10:00	\N
4592	4R1	\N	E106	UHU048	L	ANP	THURSDAY	6	12:10:00	13:00:00	\N
4569	4R1	\N	E108	UHU049	L	ANS	FRIDAY	3	09:40:00	10:30:00	\N
4570	4R1	\N	E108	UHU047	L	RKS	FRIDAY	4	10:30:00	11:20:00	\N
4571	4R1	\N	E108	UCT732	L	SMG	FRIDAY	5	11:20:00	12:10:00	\N
4572	4R1	\N	E106	UCT701	L	ASH	FRIDAY	6	12:10:00	13:00:00	\N
4625	4C1	\N	E104	UCS802	L	NKA	MONDAY	5	11:20:00	12:10:00	\N
4626	4C1	\N	E104	UHU005	L	RR	MONDAY	6	12:10:00	13:00:00	\N
4650	4C1	\N	E104	UHU005	L	RR	WEDNESDAY	5	11:20:00	12:10:00	\N
4651	4C1	\N	E104	UCS802	L	NKA	WEDNESDAY	6	12:10:00	13:00:00	\N
4618	4C1	\N	E104	UCS802	L	NKA	FRIDAY	4	10:30:00	11:20:00	\N
4588	\N	4R1C	E313	UHU048	P	\N	MONDAY	10	15:30:00	17:10:00	\N
4605	\N	4R1A	L002	UCT703	P	IC	TUESDAY	10	15:30:00	17:10:00	\N
4606	\N	4R1B	F201	UHU049	P	\N	TUESDAY	10	15:30:00	17:10:00	\N
4607	\N	4R1C	L302	UCT701	P	ASH	TUESDAY	10	15:30:00	17:10:00	\N
4628	\N	4C1A	F304	UHU005	P	\N	MONDAY	10	15:30:00	17:10:00	\N
4640	\N	4C1D	\N	SM	P	\N	THURSDAY	11	16:20:00	18:00:00	\N
4647	\N	4C1A	L002	UMC743	P	KUC	TUESDAY	12	17:10:00	18:50:00	\N
4568	4G1	\N	F208	UBT837	L	\N	WEDNESDAY	6	12:10:00	13:00:00	Second Week
4643	4C1	\N	LP106	UCS751	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
4655	4C1	\N	\N	LC25	L	\N	WEDNESDAY	11	16:20:00	17:10:00	\N
4657	4C2	\N	\N	LC18	L	\N	FRIDAY	2	08:50:00	09:40:00	\N
4659	4C2	\N	\N	LC17	L	\N	FRIDAY	4	10:30:00	11:20:00	\N
1352	\N	1B7C	B223	UHU003	P	\N	TUESDAY	1	08:00:00	09:40:00	\N
4658	\N	4C2E	F304	UHU005	P	\N	FRIDAY	3	09:40:00	11:20:00	\N
4667	4C2	\N	\N	MNU	L	\N	MONDAY	6	12:10:00	13:00:00	\N
4670	4C2	\N	\N	LC19	L	\N	MONDAY	11	16:20:00	17:10:00	\N
4672	4C2	\N	\N	LC17	L	\N	THURSDAY	2	08:50:00	09:40:00	\N
4688	\N	4C2A	L302	UCS751	P	PSR	WEDNESDAY	3	09:40:00	11:20:00	\N
4676	4C2	\N	\N	LC18	L	\N	THURSDAY	9	14:40:00	15:30:00	\N
4680	4C2	\N	\N	LC17	L	\N	TUESDAY	2	08:50:00	09:40:00	\N
4700	\N	4C3I	E205	UHU005	P	\N	FRIDAY	3	09:40:00	11:20:00	\N
4704	\N	4C3A	L429	UCS802	P	RTA-RA	MONDAY	3	09:40:00	11:20:00	\N
4683	4C2	\N	LP106	UCS751	L	\N	TUESDAY	5	11:20:00	12:10:00	\N
4686	\N	4C2A	\N	AS	T	\N	TUESDAY	9	14:40:00	15:30:00	\N
4692	4C2	\N	\N	LC18	L	\N	WEDNESDAY	6	12:10:00	13:00:00	\N
4697	4C2	\N	\N	LC18	L	\N	WEDNESDAY	11	16:20:00	17:10:00	\N
4699	4C3	\N	\N	LC20	L	\N	FRIDAY	2	08:50:00	09:40:00	\N
4701	4C3	\N	\N	LC21	L	\N	FRIDAY	4	10:30:00	11:20:00	\N
4708	4C3	\N	\N	LC20	L	\N	MONDAY	11	16:20:00	17:10:00	\N
4711	\N	4C3E	\N	M	T	\N	THURSDAY	2	08:50:00	09:40:00	\N
4712	4C3	\N	\N	LC21	L	\N	THURSDAY	2	08:50:00	09:40:00	\N
4717	\N	4C3B	F304	UHU005	P	\N	TUESDAY	3	09:40:00	11:20:00	\N
4718	\N	4C3C	E205	UHU005	P	\N	TUESDAY	3	09:40:00	11:20:00	\N
4719	\N	4C3G	L106	UCS802	P	REG-RA	TUESDAY	3	09:40:00	11:20:00	\N
4721	\N	4C3C	\N	AS	T	\N	TUESDAY	4	10:30:00	11:20:00	\N
4722	4C3	\N	\N	LC19	L	\N	TUESDAY	4	10:30:00	11:20:00	\N
4723	4C3	\N	LP106	UCS751	L	\N	TUESDAY	5	11:20:00	12:10:00	\N
4720	\N	4C3H	L107	UCS802	P	SKH	TUESDAY	3	09:40:00	11:20:00	\N
4735	4C3	\N	\N	LC19	L	\N	WEDNESDAY	4	10:30:00	11:20:00	\N
4730	\N	4C3C	L429	UCS802	P	\N	WEDNESDAY	3	09:40:00	11:20:00	\N
4740	4C4	\N	\N	LC22	L	\N	FRIDAY	6	12:10:00	13:00:00	\N
4663	4C2	\N	E104	UCS802	L	SHB	MONDAY	4	10:30:00	11:20:00	\N
4716	4C3	\N	T101	UCS802	L	SKH	TUESDAY	2	08:50:00	09:40:00	\N
4681	4C2	\N	E104	UHU005	L	RR	TUESDAY	3	09:40:00	10:30:00	\N
4682	4C2	\N	E104	UCS802	L	SHB	TUESDAY	4	10:30:00	11:20:00	\N
4729	4C3	\N	E101	UHU005	L	RKS	WEDNESDAY	2	08:50:00	09:40:00	\N
4736	4C3	\N	T101	UCS802	L	SKH	WEDNESDAY	5	11:20:00	12:10:00	\N
4673	4C2	\N	E104	UCS802	L	SHB	THURSDAY	4	10:30:00	11:20:00	\N
4714	4C3	\N	E103	UCS802	L	SKH	THURSDAY	10	15:30:00	16:20:00	\N
4715	4C3	\N	E103	UHU005	L	RKS	THURSDAY	11	16:20:00	17:10:00	\N
4731	\N	4C3D	F304	UHU005	P	\N	WEDNESDAY	3	09:40:00	11:20:00	\N
4732	\N	4C3F	F315	UHU005	P	\N	WEDNESDAY	3	09:40:00	11:20:00	\N
4664	\N	4C2B	F304	UHU005	P	\N	MONDAY	5	11:20:00	13:00:00	\N
4665	\N	4C2G	L106	UCS802	P	SHB	MONDAY	5	11:20:00	13:00:00	\N
4666	\N	4C2H	L107	UCS802	P	\N	MONDAY	5	11:20:00	13:00:00	\N
4690	\N	4C2B	L429	UCS802	P	\N	WEDNESDAY	5	11:20:00	13:00:00	\N
4691	\N	4C2G	F304	UHU005	P	\N	WEDNESDAY	5	11:20:00	13:00:00	\N
4702	\N	4C3D	L429	UCS802	P	RUB	FRIDAY	5	11:20:00	13:00:00	\N
4705	\N	4C3B	L429	UCS802	P	LKAR	MONDAY	5	11:20:00	13:00:00	\N
4738	\N	4C4D	F304	UHU005	P	\N	FRIDAY	5	11:20:00	13:00:00	\N
4739	\N	4C4H	F316	UHU005	P	\N	FRIDAY	5	11:20:00	13:00:00	\N
4743	\N	4C4F	F316	UHU005	P	\N	MONDAY	5	11:20:00	13:00:00	\N
4675	\N	4C2H	E205	UHU005	P	\N	THURSDAY	8	13:50:00	15:30:00	\N
4685	\N	4C2A	F304	UHU005	P	\N	TUESDAY	8	13:50:00	15:30:00	\N
4693	\N	4C2C	L106	UCS802	P	NS	WEDNESDAY	8	13:50:00	15:30:00	\N
4694	\N	4C2D	L107	UCS802	P	AA	WEDNESDAY	8	13:50:00	15:30:00	\N
4725	\N	4C3E	L106	UCS802	P	GUS-RA	TUESDAY	8	13:50:00	15:30:00	\N
4726	\N	4C3F	L107	UCS802	P	AA	TUESDAY	8	13:50:00	15:30:00	\N
4741	\N	4C4E	L106	UCS802	P	ARS-RA	FRIDAY	8	13:50:00	15:30:00	\N
4669	\N	4C2Z	E205	UHU005	P	\N	MONDAY	10	15:30:00	17:10:00	\N
4695	\N	4C2A	L002	UCS802	P	SKH	WEDNESDAY	10	15:30:00	17:10:00	\N
4696	\N	4C2I	E205	UHU005	P	\N	WEDNESDAY	10	15:30:00	17:10:00	\N
4707	\N	4C3H	T105	UHU005	P	\N	MONDAY	10	15:30:00	17:10:00	\N
4687	\N	4C2A	L007	UMC743	P	KUC	TUESDAY	12	17:10:00	18:50:00	\N
4728	\N	4C3A	L008	UMC743	P	KUC	TUESDAY	12	17:10:00	18:50:00	\N
4684	4C2	\N	LP106	UCS751	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
4724	4C3	\N	LP106	UCS751	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
4744	4C4	\N	\N	LC22	L	\N	MONDAY	6	12:10:00	13:00:00	\N
4748	4C4	\N	\N	LC22	L	\N	MONDAY	11	16:20:00	17:10:00	\N
1353	\N	1B7D	C309	UHU003	P	\N	TUESDAY	1	08:00:00	09:40:00	\N
4754	4C4	\N	\N	LC21	L	\N	TUESDAY	2	08:50:00	09:40:00	\N
4755	4C4	\N	LP106	UCS751	L	\N	TUESDAY	5	11:20:00	12:10:00	\N
4750	\N	4C4C	L106	UCS802	P	NKA	THURSDAY	3	09:40:00	11:20:00	\N
4751	\N	4C4D	L107	UCS802	P	SKH	THURSDAY	3	09:40:00	11:20:00	\N
4764	4C4	\N	\N	LC21	L	\N	WEDNESDAY	6	12:10:00	13:00:00	\N
4817	\N	4Q2D	F302	UHU005	P	\N	TUESDAY	3	09:40:00	11:20:00	\N
4761	\N	4C4A	L002	UCS802	P	RUB	WEDNESDAY	5	11:20:00	13:00:00	\N
4762	\N	4C4B	T106	UHU005	P	\N	WEDNESDAY	5	11:20:00	13:00:00	\N
4763	\N	4C4G	F316	UHU005	P	\N	WEDNESDAY	5	11:20:00	13:00:00	\N
4775	\N	4Q1A	T105	UHU005	P	\N	THURSDAY	5	11:20:00	13:00:00	\N
4781	4Q1	\N	\N	LC20	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
4752	\N	4C4F	L002	UCS802	P	RSD-RA	THURSDAY	8	13:50:00	15:30:00	\N
4769	\N	4Q1G	L429	UCS802	P	RTA-RA	FRIDAY	8	13:50:00	15:30:00	\N
4785	4Q1	\N	LP106	UCS751	L	\N	TUESDAY	5	11:20:00	12:10:00	\N
4792	4Q1	\N	\N	LC25	L	\N	TUESDAY	11	16:20:00	17:10:00	\N
4795	4Q1	\N	\N	LC25	L	\N	WEDNESDAY	9	14:40:00	15:30:00	\N
4797	4Q1	\N	\N	LC26	L	\N	WEDNESDAY	11	16:20:00	17:10:00	\N
4782	\N	4Q1H	L429	UCS802	P	ARS-RA	THURSDAY	8	13:50:00	15:30:00	\N
4787	\N	4Q1C	F316	UHU005	P	\N	TUESDAY	8	13:50:00	15:30:00	\N
4806	4Q2	\N	\N	LC26	L	\N	FRIDAY	9	14:40:00	15:30:00	\N
4788	\N	4Q1E	F302	UHU005	P	\N	TUESDAY	8	13:50:00	15:30:00	\N
4813	4Q2	\N	\N	LC25	L	\N	THURSDAY	9	14:40:00	15:30:00	\N
4816	4Q2	\N	\N	LC26	L	\N	THURSDAY	11	16:20:00	17:10:00	\N
4818	4Q2	\N	LP106	UCS751	L	\N	TUESDAY	5	11:20:00	12:10:00	\N
4794	\N	4Q1G	F302	UHU005	P	\N	WEDNESDAY	8	13:50:00	15:30:00	\N
4804	\N	4Q2F	F304	UHU005	P	\N	FRIDAY	8	13:50:00	15:30:00	\N
4805	\N	4Q2G	F302	UHU005	P	\N	FRIDAY	8	13:50:00	15:30:00	\N
4810	\N	4Q2B	F302	UHU005	P	\N	THURSDAY	8	13:50:00	15:30:00	\N
4811	\N	4Q2E	F303	UHU005	P	\N	THURSDAY	8	13:50:00	15:30:00	\N
4830	4F1	\N	C211	UEC630	L	\N	MONDAY	8	13:50:00	14:40:00	\N
4829	4F1	\N	B209	UEC719	L	RSK	MONDAY	6	12:10:00	13:00:00	\N
4770	4Q1	\N	T101	UCS802	L	KAR	MONDAY	4	10:30:00	11:20:00	\N
4807	4Q2	\N	T101	UCS802	L	RUB	MONDAY	5	11:20:00	12:10:00	\N
4771	4Q1	\N	T101	UHU005	L	SPT	MONDAY	7	13:00:00	13:50:00	\N
4783	4Q1	\N	T101	UHU005	L	SPT	TUESDAY	3	09:40:00	10:30:00	\N
4784	4Q1	\N	T101	UCS802	L	KAR	TUESDAY	4	10:30:00	11:20:00	\N
4757	4C4	\N	T101	UHU005	L	SPT	TUESDAY	8	13:50:00	14:40:00	\N
4758	4C4	\N	T101	UCS802	L	SKH	TUESDAY	9	14:40:00	15:30:00	\N
4822	4Q2	\N	\N	LC22	L	RUB	TUESDAY	9	14:40:00	15:30:00	\N
4825	4Q2	\N	T101	UHU005	L	SPT	WEDNESDAY	3	09:40:00	10:30:00	\N
4826	4Q2	\N	T101	UCS802	L	RUB	WEDNESDAY	4	10:30:00	11:20:00	\N
4765	4C4	\N	T101	UHU005	L	SPT	WEDNESDAY	8	13:50:00	14:40:00	\N
4766	4C4	\N	T101	UCS802	L	SKH	WEDNESDAY	9	14:40:00	15:30:00	\N
4749	4C4	\N	T101	UCS802	L	SKH	THURSDAY	2	08:50:00	09:40:00	\N
4774	4Q1	\N	T101	UCS802	L	KAR	THURSDAY	4	10:30:00	11:20:00	\N
4800	4Q2	\N	T101	UHU005	L	SPT	FRIDAY	3	09:40:00	10:30:00	\N
4801	4Q2	\N	T101	UCS802	L	RUB	FRIDAY	4	10:30:00	11:20:00	\N
4812	\N	4Q2H	F310	UHU005	P	\N	THURSDAY	8	13:50:00	15:30:00	\N
4820	\N	4Q2A	E308	UHU005	P	\N	TUESDAY	8	13:50:00	15:30:00	\N
4746	\N	4C4C	T106	UHU005	P	\N	MONDAY	10	15:30:00	17:10:00	\N
4747	\N	4C4E	F316	UHU005	P	\N	MONDAY	10	15:30:00	17:10:00	\N
4767	\N	4C4G	L106	UCS802	P	ARS-RA	WEDNESDAY	10	15:30:00	17:10:00	\N
4768	\N	4C4H	L107	UCS802	P	RTA-RA	WEDNESDAY	10	15:30:00	17:10:00	\N
4773	\N	4Q1D	F302	UHU005	P	\N	MONDAY	10	15:30:00	17:10:00	\N
4789	\N	4Q1A	L106	UCS802	P	GUS-RA	TUESDAY	10	15:30:00	17:10:00	\N
4790	\N	4Q1B	L107	UCS802	P	AA	TUESDAY	10	15:30:00	17:10:00	\N
4791	\N	4Q1F	F302	UHU005	P	\N	TUESDAY	10	15:30:00	17:10:00	\N
4796	\N	4Q1H	F302	UHU005	P	\N	WEDNESDAY	10	15:30:00	17:10:00	\N
4814	\N	4Q2B	L429	UCS802	P	\N	THURSDAY	10	15:30:00	17:10:00	\N
4815	\N	4Q2C	F302	UHU005	P	\N	THURSDAY	10	15:30:00	17:10:00	\N
4831	\N	4F1A	C211	UEC719	P	RSK	MONDAY	10	15:30:00	17:10:00	\N
4760	\N	4C4A	L010	UMC743	P	KUC	TUESDAY	12	17:10:00	18:50:00	\N
4793	\N	4Q1A	L011	UMC743	P	KUC	TUESDAY	12	17:10:00	18:50:00	\N
4823	\N	4Q2A	L004	UMC743	P	KUC	TUESDAY	12	17:10:00	18:50:00	\N
4756	4C4	\N	LP106	UCS751	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
4786	4Q1	\N	LP106	UCS751	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
4819	4Q2	\N	LP106	UCS751	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
1400	\N	1B8D	D119	UES101	P	\N	THURSDAY	1	08:00:00	09:40:00	\N
4896	\N	4E1B	C220	UEI801	P	SWT	THURSDAY	3	09:40:00	11:20:00	\N
4837	4F1	\N	B209	UEC752	L	\N	TUESDAY	5	11:20:00	12:10:00	\N
4859	\N	4F2A	B203	UEC720	P	RAK	WEDNESDAY	4	10:30:00	12:10:00	\N
4884	\N	4E1B	C220	UEI801	P	SWT	FRIDAY	4	10:30:00	12:10:00	\N
4843	4F1	\N	B106	UEC752	L	\N	WEDNESDAY	8	13:50:00	14:40:00	\N
4844	4F1	\N	\N	.0.	L	\N	WEDNESDAY	9	14:40:00	15:30:00	\N
4849	\N	4F2C	B203	UEC720	P	RAK	MONDAY	5	11:20:00	13:00:00	\N
4850	\N	4F2D	B203	UEC720	P	RAK	MONDAY	5	11:20:00	13:00:00	\N
4851	4F2	\N	B106	UEC752	L	\N	MONDAY	5	11:20:00	12:10:00	\N
4863	\N	4S1D	C113	ULC603	P	TA11	FRIDAY	5	11:20:00	13:00:00	\N
4853	\N	4F2A	C211	UEC719	P	AMJ	THURSDAY	8	13:50:00	15:30:00	\N
4854	\N	4F2B	C211	UEC719	P	AMJ	THURSDAY	8	13:50:00	15:30:00	\N
4861	\N	4S1A	E301	ULC703	T	ASG	FRIDAY	3	09:40:00	10:30:00	\N
4876	\N	4S1A	C113	ULC603	P	RPN	TUESDAY	8	13:50:00	15:30:00	\N
4864	\N	4S1B	E301	ULC703	T	ASG	FRIDAY	6	12:10:00	13:00:00	\N
4880	\N	4S1E	C113	ULC603	P	TA10	WEDNESDAY	8	13:50:00	15:30:00	\N
4832	\N	4F1B	C211	UEC719	P	RSK	MONDAY	10	15:30:00	17:10:00	\N
4833	\N	4F1C	B203	UEC720	P	RAK	MONDAY	10	15:30:00	17:10:00	\N
4870	\N	4S1C	E313	ULC703	T	ASG	THURSDAY	8	13:50:00	14:40:00	\N
4871	4S1	\N	C323	UCS646	L	\N	THURSDAY	9	14:40:00	15:30:00	\N
4834	\N	4F1D	B203	UEC720	P	RAK	MONDAY	10	15:30:00	17:10:00	\N
4839	\N	4F1A	B203	UEC720	P	RAK	TUESDAY	10	15:30:00	17:10:00	\N
4840	\N	4F1B	B203	UEC720	P	RAK	TUESDAY	10	15:30:00	17:10:00	\N
4875	\N	4S1E	B208	ULC703	T	ASG	TUESDAY	6	12:10:00	13:00:00	\N
4877	4S1	\N	B208	UCS646	L	\N	TUESDAY	10	15:30:00	16:20:00	\N
4879	4S1	\N	C323	UCS646	L	\N	WEDNESDAY	3	09:40:00	10:30:00	\N
4881	\N	4S1D	E313	ULC703	T	ASG	WEDNESDAY	9	14:40:00	15:30:00	\N
4845	\N	4F1C	C211	UEC719	P	RSK	WEDNESDAY	10	15:30:00	17:10:00	\N
4846	\N	4F1D	C211	UEC719	P	RSK	WEDNESDAY	10	15:30:00	17:10:00	\N
4885	\N	4E1A	E108	UEI801	T	TA8	FRIDAY	7	13:00:00	13:50:00	\N
4886	\N	4E1B	E107	UEI801	T	SWT	FRIDAY	7	13:00:00	13:50:00	\N
4887	4E1	\N	C113	UEI735	L	\N	FRIDAY	8	13:50:00	14:40:00	\N
4888	4E1	\N	E307	?/UEI7	L	\N	FRIDAY	10	15:30:00	16:20:00	\N
4889	4E1	\N	E107	UEI744	L	\N	MONDAY	7	13:00:00	13:50:00	\N
4891	\N	4E1B	E107	UEI801	T	TA8	MONDAY	8	13:50:00	14:40:00	\N
4855	\N	4F2C	C211	UEC719	P	RSK	THURSDAY	10	15:30:00	17:10:00	\N
4894	4E1	\N	LT101	UCS002	L	\N	THURSDAY	1	08:00:00	08:50:00	\N
4895	4E1	\N	LT102	UTD004	L	\N	THURSDAY	2	08:50:00	09:40:00	\N
4897	4E1	\N	E107	UEI744	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
4899	4E1	\N	D206B	UEI712	L	\N	THURSDAY	9	14:40:00	15:30:00	\N
4838	4F1	\N	F208	UEC630	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
4893	4E1	\N	E108	UEI735	L	\N	MONDAY	11	16:20:00	17:10:00	Second Week
4903	4E1	\N	LT101	UCS002	L	\N	WEDNESDAY	6	12:10:00	13:00:00	\N
4904	4E1	\N	LT102	UTD004	L	\N	WEDNESDAY	7	13:00:00	13:50:00	\N
4902	4E1	\N	E103	UEI712	L	\N	TUESDAY	11	16:20:00	17:10:00	\N
4898	4E1	\N	E107	UEI744	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
4878	4S1	\N	B301	UCS646	L	\N	TUESDAY	11	16:20:00	17:10:00	Second Week
4907	4E1	\N	E108	UEI735	L	\N	WEDNESDAY	11	16:20:00	17:10:00	Second Week
4911	4D1	\N	E107	UEE744	L	\N	MONDAY	4	10:30:00	11:20:00	\N
4915	4D1	\N	LT101	UCS002	L	\N	THURSDAY	1	08:00:00	08:50:00	\N
4918	\N	4D1D	E107	UMA601	T	TA6	THURSDAY	3	09:40:00	10:30:00	\N
4866	4S1	\N	B208	ULC703	L	ASG	MONDAY	3	09:40:00	10:30:00	\N
4847	4F2	\N	B209	UEC720	L	RAK	MONDAY	3	09:40:00	10:30:00	\N
4867	4S1	\N	B208	ULC603	L	RPN	MONDAY	4	10:30:00	11:20:00	\N
4848	4F2	\N	B209	UEC719	L	AMJ	MONDAY	4	10:30:00	11:20:00	\N
4912	4D1	\N	E107	ULC603	L	SKA	MONDAY	5	11:20:00	12:10:00	\N
4868	4S1	\N	B208	ULC701	L	PAW	MONDAY	5	11:20:00	12:10:00	\N
4892	4E1	\N	E107	UEI801	L	SNP	MONDAY	10	15:30:00	16:20:00	\N
4872	4S1	\N	B208	ULC701	L	PAW	TUESDAY	3	09:40:00	10:30:00	\N
4873	4S1	\N	B208	ULC603	L	RPN	TUESDAY	4	10:30:00	11:20:00	\N
4858	4F2	\N	B209	UEC720	L	RAK	TUESDAY	4	10:30:00	11:20:00	\N
4874	4S1	\N	B208	ULC703	L	ASG	TUESDAY	5	11:20:00	12:10:00	\N
4901	4E1	\N	E107	UEI801	L	SNP	TUESDAY	10	15:30:00	16:20:00	\N
4841	4F1	\N	B209	UEC720	L	JSK	WEDNESDAY	4	10:30:00	11:20:00	\N
4842	4F1	\N	B209	UEC719	L	RSK	WEDNESDAY	5	11:20:00	12:10:00	\N
4905	4E1	\N	E107	UEI712	L	ROS	WEDNESDAY	9	14:40:00	15:30:00	\N
4906	4E1	\N	E107	UEI801	L	SNP	WEDNESDAY	10	15:30:00	16:20:00	\N
4882	4S1	\N	B208	ULC603	L	RPN	WEDNESDAY	10	15:30:00	16:20:00	\N
4883	4S1	\N	B208	ULC703	L	ASG	WEDNESDAY	11	16:20:00	17:10:00	\N
4916	4D1	\N	LT102	UTD004	L	VK	THURSDAY	2	08:50:00	09:40:00	\N
4852	4F2	\N	B209	UEC719	L	AMJ	THURSDAY	4	10:30:00	11:20:00	\N
4835	4F1	\N	F203	UEC630	L	GTJ	THURSDAY	5	11:20:00	12:10:00	\N
4836	4F1	\N	B209	UEC719	L	RSK	THURSDAY	6	12:10:00	13:00:00	\N
4900	4E1	\N	E107	UEI712	L	ROS	THURSDAY	11	16:20:00	17:10:00	\N
4908	4D1	\N	E107	UMA601	L	DM	FRIDAY	4	10:30:00	11:20:00	\N
4862	4S1	\N	B208	ULC701	L	PAW	FRIDAY	4	10:30:00	11:20:00	\N
4909	4D1	\N	E107	ULC603	L	SKA	FRIDAY	5	11:20:00	12:10:00	\N
4931	\N	4O1A	C328	UEC823	P	MKA	FRIDAY	1	08:00:00	09:40:00	\N
4925	\N	4D1B	E105	UMA601	T	DM	TUESDAY	10	15:30:00	16:20:00	\N
4926	\N	4D1C	E108	UMA601	T	TA6	TUESDAY	10	15:30:00	16:20:00	\N
4928	4D1	\N	C113	UEE744	L	\N	WEDNESDAY	4	10:30:00	11:20:00	\N
4929	4D1	\N	LT101	UCS002	L	\N	WEDNESDAY	6	12:10:00	13:00:00	\N
4927	\N	4D1D	C113	ULC603	P	TA10	WEDNESDAY	2	08:50:00	10:30:00	\N
4956	\N	4O1C	C327	UEC642	P	AJK	WEDNESDAY	3	09:40:00	11:20:00	\N
4957	\N	4O1E	C210	UEC640	P	HVR	WEDNESDAY	3	09:40:00	11:20:00	\N
4958	\N	4O1F	C327	UEC642	P	AJK	WEDNESDAY	3	09:40:00	11:20:00	\N
4938	4O1	\N	C202	UEC735	L	\N	MONDAY	8	13:50:00	14:40:00	\N
4941	4O1	\N	LT101	UCS002	L	\N	THURSDAY	1	08:00:00	08:50:00	\N
4942	4O1	\N	LT102	UTD004	L	\N	THURSDAY	2	08:50:00	09:40:00	\N
4945	\N	4O1D	C333	UEC642	P	SS	THURSDAY	5	11:20:00	13:00:00	\N
4946	\N	4O1E	C333	UEC642	P	SS	THURSDAY	5	11:20:00	13:00:00	\N
4948	4O1	\N	B307	UEC735	L	\N	TUESDAY	5	11:20:00	12:10:00	\N
4959	4O1	\N	LT101	UCS002	L	\N	WEDNESDAY	6	12:10:00	13:00:00	\N
4960	4O1	\N	LT102	UTD004	L	\N	WEDNESDAY	7	13:00:00	13:50:00	\N
4961	4O1	\N	B307	UEC823	L	\N	WEDNESDAY	10	15:30:00	16:20:00	\N
4947	\N	4O1F	C210	UEC640	P	KSS	THURSDAY	5	11:20:00	13:00:00	\N
4968	\N	4O2A	C210	UEC640	P	KSS	THURSDAY	5	11:20:00	13:00:00	\N
4981	\N	4V1A	C221	UVD701	P	RS	MONDAY	5	11:20:00	13:00:00	\N
4920	\N	4D1B	C113	ULC603	P	SKA	THURSDAY	8	13:50:00	15:30:00	\N
4921	\N	4D1C	H223	UMA601	P	TA6	THURSDAY	8	13:50:00	15:30:00	\N
4977	\N	4V1C	B311	UEC519	T	\N	FRIDAY	5	11:20:00	12:10:00	\N
4934	\N	4O1A	C333	UEC642	P	SS	FRIDAY	8	13:50:00	15:30:00	\N
4935	\N	4O1B	C333	UEC642	P	SS	FRIDAY	8	13:50:00	15:30:00	\N
4982	\N	4V1B	F203	UEC519	T	HSS	MONDAY	5	11:20:00	12:10:00	\N
4950	\N	4O1A	C202	UEC735	P	DVG	TUESDAY	8	13:50:00	15:30:00	\N
4984	\N	4V1A	B209	UEC519	T	HSS	MONDAY	10	15:30:00	16:20:00	\N
4985	4V1	\N	F303	UEC634	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
4951	\N	4O1C	C210	UEC640	P	KSS	TUESDAY	8	13:50:00	15:30:00	\N
4922	\N	4D1C	C113	ULC603	P	TA10	THURSDAY	10	15:30:00	17:10:00	\N
4939	\N	4O1A	C210	UEC640	P	KSS	MONDAY	10	15:30:00	17:10:00	\N
4940	\N	4O1B	C210	UEC640	P	KSS	MONDAY	10	15:30:00	17:10:00	\N
5003	\N	4I1C	C113	UME708	P	SJ	FRIDAY	10	15:30:00	17:10:00	\N
4997	\N	4I1B	F309	UME722	T	VDS	FRIDAY	2	08:50:00	09:40:00	\N
5007	4I1	\N	F206	UCS760	L	\N	MONDAY	6	12:10:00	13:00:00	\N
4949	4O1	\N	B209	UEC752	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
5001	\N	4I1A	F110	UME715	T	\N	FRIDAY	8	13:50:00	14:40:00	\N
5002	4I1	\N	\N	ASO	L	\N	FRIDAY	9	14:40:00	15:30:00	\N
5004	4I1	\N	B302	URA731	L	\N	MONDAY	1	08:00:00	08:50:00	\N
5005	4I1	\N	LP108	URA745	L	\N	MONDAY	4	10:30:00	11:20:00	\N
5006	4I1	\N	F206	UCS760	L	\N	MONDAY	5	11:20:00	12:10:00	\N
4937	4O1	\N	B307	UEC642	L	AJK	MONDAY	4	10:30:00	11:20:00	\N
4966	4O2	\N	B307	UEC640	L	KSS	MONDAY	5	11:20:00	12:10:00	\N
4967	4O2	\N	B307	UEC642	L	SS	MONDAY	6	12:10:00	13:00:00	\N
4983	4V1	\N	F108	UVD701	L	UKS	MONDAY	9	14:40:00	15:30:00	\N
4988	4V1	\N	E107	UVD701	L	RS	TUESDAY	3	09:40:00	10:30:00	\N
4971	4O2	\N	B307	UEC642	L	SS	TUESDAY	4	10:30:00	11:20:00	\N
4989	4V1	\N	F316	UVD714	L	UKS	TUESDAY	5	11:20:00	12:10:00	\N
4990	4V1	\N	B309	UEC519	L	HSS	TUESDAY	6	12:10:00	13:00:00	\N
4923	4D1	\N	E107	ULC603	L	SKA	TUESDAY	8	13:50:00	14:40:00	\N
4930	4D1	\N	LT102	UTD004	L	VK	WEDNESDAY	7	13:00:00	13:50:00	\N
4995	4V1	\N	B309	UEC519	L	HSS	WEDNESDAY	10	15:30:00	16:20:00	\N
4943	4O1	\N	B307	UEC642	L	AJK	THURSDAY	3	09:40:00	10:30:00	\N
4944	4O1	\N	B307	UEC640	L	HVR	THURSDAY	4	10:30:00	11:20:00	\N
4986	4V1	\N	F303	UEC634	L	AJK	THURSDAY	6	12:10:00	13:00:00	\N
4998	4I1	\N	F206	UME722	L	JPT	FRIDAY	3	09:40:00	10:30:00	\N
4932	4O1	\N	B307	UEC642	L	AJK	FRIDAY	3	09:40:00	10:30:00	\N
4999	4I1	\N	F206	UME708	L	SJ	FRIDAY	4	10:30:00	11:20:00	\N
4962	4O2	\N	B307	UEC640	L	KSS	FRIDAY	5	11:20:00	12:10:00	\N
4963	4O2	\N	B307	UEC642	L	SS	FRIDAY	6	12:10:00	13:00:00	\N
4978	4V1	\N	B309	UEC519	L	HSS	FRIDAY	6	12:10:00	13:00:00	\N
5000	4I1	\N	F110	URA753	L	\N	FRIDAY	5	11:20:00	12:10:00	Second Week
4924	4D1	\N	E108	UEE744	L	\N	TUESDAY	9	14:40:00	15:30:00	Second Week
4933	4O1	\N	F303	UEC735	L	\N	FRIDAY	4	10:30:00	11:20:00	Second Week
656	\N	1A5D	B105	UES013	P	\N	WEDNESDAY	1	08:00:00	09:40:00	Second Week
5023	\N	4I1B	D101	UME722	P	JPT	WEDNESDAY	3	09:40:00	11:20:00	\N
5013	\N	4I1A	\N	CAPSTO	T	\N	THURSDAY	10	15:30:00	16:20:00	\N
5015	\N	4I1A	F309	UME722	T	JPT	TUESDAY	2	08:50:00	09:40:00	\N
5016	4I1	\N	F207	URA753	L	\N	TUESDAY	4	10:30:00	11:20:00	\N
5017	4I1	\N	LP108	URA745	L	\N	TUESDAY	5	11:20:00	12:10:00	\N
5019	4I1	\N	H214	URA751	L	\N	TUESDAY	8	13:50:00	14:40:00	\N
5020	4I1	\N	L008	UCS671	L	\N	TUESDAY	10	15:30:00	16:20:00	\N
5031	\N	4W1A	D101	UME722	P	TKB	FRIDAY	3	09:40:00	11:20:00	\N
5025	\N	4I1C	F309	UME722	T	JPT	WEDNESDAY	6	12:10:00	13:00:00	\N
5032	\N	4W1B	H107	URA701	P	RAR	FRIDAY	3	09:40:00	11:20:00	\N
5045	\N	4W1C	D101	URA701	P	RAR	WEDNESDAY	5	11:20:00	13:00:00	\N
5033	\N	4W1C	F309	UME722	T	VDS	FRIDAY	3	09:40:00	10:30:00	\N
5035	4W1	\N	B302	URA731	L	\N	MONDAY	1	08:00:00	08:50:00	\N
5012	\N	4I1A	H214	URA751	P	\N	THURSDAY	8	13:50:00	15:30:00	\N
5026	\N	4I1A	L429	UCS760	P	HMK	WEDNESDAY	8	13:50:00	15:30:00	\N
5038	\N	4W1A	\N	CAPSTO	T	\N	THURSDAY	10	15:30:00	16:20:00	\N
5040	4W1	\N	L010	UCS671	L	\N	TUESDAY	10	15:30:00	16:20:00	\N
5027	\N	4I1B	L302	UCS760	P	ABS-CRA	WEDNESDAY	8	13:50:00	15:30:00	\N
5028	\N	4I1A	C113	UEE703	P	TA16	WEDNESDAY	10	15:30:00	17:10:00	\N
5044	\N	4W1A	F310	UME722	T	TKB	WEDNESDAY	5	11:20:00	12:10:00	\N
5046	\N	4W1B	F310	UME722	T	TKB	WEDNESDAY	6	12:10:00	13:00:00	\N
5034	\N	4W1B	D101	UME722	P	TKB	FRIDAY	10	15:30:00	17:10:00	\N
5047	\N	4W1A	L429	UCS760	P	HMK	WEDNESDAY	10	15:30:00	17:10:00	\N
5052	4H1	\N	F206	URA753	L	\N	FRIDAY	5	11:20:00	12:10:00	\N
5056	4H1	\N	\N	DMG	L	\N	MONDAY	2	08:50:00	09:40:00	\N
5057	4H1	\N	F207	URA753	L	\N	MONDAY	3	09:40:00	10:30:00	\N
5058	4H1	\N	F206	UME742	L	\N	MONDAY	4	10:30:00	11:20:00	\N
5059	4H1	\N	F206	UCS760	L	\N	MONDAY	5	11:20:00	12:10:00	\N
5061	4H1	\N	F206	UME752	L	\N	MONDAY	8	13:50:00	14:40:00	\N
5062	4H1	\N	B303	URA731	L	\N	MONDAY	9	14:40:00	15:30:00	\N
5048	\N	4W1B	L302	UCS760	P	ABS-CRA	WEDNESDAY	10	15:30:00	17:10:00	\N
5067	\N	4H1A	\N	CAPSTO	T	\N	THURSDAY	10	15:30:00	16:20:00	\N
5068	4H1	\N	F206	UME752	L	\N	TUESDAY	3	09:40:00	10:30:00	\N
5069	4H1	\N	F207	URA753	L	\N	TUESDAY	4	10:30:00	11:20:00	\N
5070	4H1	\N	F207	UME730	L	\N	TUESDAY	5	11:20:00	12:10:00	\N
5074	4H1	\N	CSED	UCS668	L	\N	WEDNESDAY	1	08:00:00	08:50:00	\N
5075	4H1	\N	F206	UME754	L	\N	WEDNESDAY	5	11:20:00	12:10:00	\N
5073	\N	4H1A	H107	UME730	P	SAT	TUESDAY	10	15:30:00	17:10:00	\N
5060	4H1	\N	F206	UCS760	L	\N	MONDAY	6	12:10:00	13:00:00	\N
5080	\N	4H2A	\N	CAPSTO	T	\N	THURSDAY	10	15:30:00	16:20:00	\N
5018	4I1	\N	F111	URA745	L	\N	TUESDAY	6	12:10:00	13:00:00	Second Week
5071	4H1	\N	F207	UME730	L	\N	TUESDAY	6	12:10:00	13:00:00	Second Week
335	1A1	\N	LP101	UCB009	L	SBA	MONDAY	2	08:50:00	09:40:00	\N
622	1A5	\N	LP102	UMA022	L	SS	MONDAY	2	08:50:00	09:40:00	\N
11	1X1	\N	T105	UES013	L	AMT	MONDAY	2	08:50:00	09:40:00	\N
220	1C1	\N	LP103	UES103	L	VAA	MONDAY	2	08:50:00	09:40:00	\N
336	1A1	\N	LP101	UEN008	L	SV	MONDAY	3	09:40:00	10:30:00	\N
556	1A4	\N	LP102	UCB009	L	VLX	MONDAY	4	10:30:00	11:20:00	\N
494	1A3	\N	LP101	UEN008	L	ADH	MONDAY	5	11:20:00	12:10:00	\N
495	1A3	\N	LP101	UES013	L	AAR	MONDAY	6	12:10:00	13:00:00	\N
792	1A8	\N	LP103	UES103	L	SUJ	MONDAY	6	12:10:00	13:00:00	\N
739	1A7	\N	LP102	UCB009	L	VT	MONDAY	10	15:30:00	16:20:00	\N
355	1A1	\N	LT102	UCB009	L	DAV	MONDAY	12	17:10:00	18:00:00	\N
681	1A6	\N	LT102	UMA022	L	MUK	MONDAY	13	18:00:00	18:50:00	\N
5043	4W1	\N	F206	UME722	L	TKB	WEDNESDAY	4	10:30:00	11:20:00	\N
5024	4I1	\N	F208	UEE708	L	SJ	WEDNESDAY	5	11:20:00	12:10:00	\N
5077	4H1	\N	F206	UCS671	L	HMG	WEDNESDAY	12	17:10:00	18:00:00	\N
5081	4H2	\N	F206	UCS671	L	HMG	WEDNESDAY	12	17:10:00	18:00:00	\N
5029	4I1	\N	F206	UCS671	L	HMG	WEDNESDAY	12	17:10:00	18:00:00	\N
5049	4W1	\N	F206	UCS671	L	HMG	WEDNESDAY	12	17:10:00	18:00:00	\N
5078	4H1	\N	F206	UCS671	L	HMG	WEDNESDAY	13	18:00:00	18:50:00	\N
5082	4H2	\N	F206	UCS671	L	HMG	WEDNESDAY	13	18:00:00	18:50:00	\N
5030	4I1	\N	F206	UCS671	L	HMG	WEDNESDAY	13	18:00:00	18:50:00	\N
5050	4W1	\N	F206	UCS671	L	HMG	WEDNESDAY	13	18:00:00	18:50:00	\N
5009	4I1	\N	F207	UEE703	L	SJ	THURSDAY	3	09:40:00	10:30:00	\N
5010	4I1	\N	F207	UME722	L	JPT	THURSDAY	4	10:30:00	11:20:00	\N
5037	4W1	\N	F206	URA701	L	RAR	THURSDAY	4	10:30:00	11:20:00	\N
5064	4H1	\N	CSED ROOM	UCS668	L	CSED ROOM	THURSDAY	5	11:20:00	12:10:00	\N
5076	4H1	\N	F110	UME741	L	\N	WEDNESDAY	6	12:10:00	13:00:00	Second Week
5065	4H1	\N	CSED	UCS668	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5053	4H1	\N	F206	UME752	L	\N	FRIDAY	6	12:10:00	13:00:00	\N
5011	4I1	\N	B303	UCS668	L	\N	THURSDAY	6	12:10:00	13:00:00	Second Week
38	1X1	\N	T105	UES013	L	AMT	TUESDAY	2	08:50:00	09:40:00	\N
867	1A9	\N	LP103	UCB009	L	DAV	TUESDAY	5	11:20:00	12:10:00	\N
86	1X2	\N	T106	UES103	L	PCH	TUESDAY	6	12:10:00	13:00:00	\N
248	1C1	\N	LP103	UCB009	L	BG	TUESDAY	10	15:30:00	16:20:00	\N
589	1A4	\N	LT102	UCB009	L	DAV	TUESDAY	13	18:00:00	18:50:00	\N
712	1A6	\N	LT102	UCB009	L	DAV	TUESDAY	13	18:00:00	18:50:00	\N
388	1A1	\N	LP101	UES103	L	CHP	WEDNESDAY	1	08:00:00	08:50:00	\N
877	1A9	\N	LP103	UEN008	L	DDK	WEDNESDAY	3	09:40:00	10:30:00	\N
769	1A7	\N	LP102	UES013	L	SSK	WEDNESDAY	7	13:00:00	13:50:00	\N
476	1A2	\N	LT102	UMA022	L	MUK	WEDNESDAY	12	17:10:00	18:00:00	\N
551	1A3	\N	LT102	UES103	L	HSP	WEDNESDAY	13	18:00:00	18:50:00	\N
607	1A4	\N	LT102	UES103	L	HSP	WEDNESDAY	13	18:00:00	18:50:00	\N
30	1X1	\N	T105	UES103	L	RAK	THURSDAY	9	14:40:00	15:30:00	\N
758	1A7	\N	LT102	UMA022	L	MUK	THURSDAY	13	18:00:00	18:50:00	\N
406	1A2	\N	LP101	UMA022	L	MUK	FRIDAY	3	09:40:00	10:30:00	\N
781	1A8	\N	LP102	UEN008	L	SV	FRIDAY	4	10:30:00	11:20:00	\N
1152	1B4	\N	LP104	UES102	L	RTK	MONDAY	2	08:50:00	09:40:00	\N
1388	1B8	\N	LP105	UMA023	L	SKS	MONDAY	3	09:40:00	10:30:00	\N
107	1J1	\N	E301	UBM001	L	DBD	MONDAY	4	10:30:00	11:20:00	\N
1273	1B6	\N	LP104	UPH013	L	SDT	MONDAY	5	11:20:00	12:10:00	\N
989	1B2	\N	LT103	UMA023	L	SSB	MONDAY	7	13:00:00	13:50:00	\N
1333	1B7	\N	LP104	UES101	L	SCS	MONDAY	7	13:00:00	13:50:00	\N
990	1B2	\N	LT103	UES102	L	VJ	MONDAY	8	13:50:00	14:40:00	\N
1090	1B3	\N	LT103	UHU003	L	PA	MONDAY	10	15:30:00	16:20:00	\N
1338	1B7	\N	LT101	UPH013	L	LKB	MONDAY	12	17:10:00	18:00:00	\N
1398	1B8	\N	LT101	UPH013	L	LKB	MONDAY	12	17:10:00	18:00:00	\N
290	1D1	\N	LT101	UPH013	L	LKB	MONDAY	12	17:10:00	18:00:00	\N
1481	1B9	\N	LP105	UHU003	L	KBJ	TUESDAY	1	08:00:00	08:50:00	\N
1108	1B3	\N	LT103	UMA023	L	SNA	TUESDAY	2	08:50:00	09:40:00	\N
197	1R1	\N	E108	UCT101	L	SMA	TUESDAY	3	09:40:00	10:30:00	\N
1191	1B4	\N	LT101	UES101	L	SBH	TUESDAY	13	18:00:00	18:50:00	\N
1493	1B9	\N	LT101	UES101	L	SBH	TUESDAY	13	18:00:00	18:50:00	\N
1258	1B5	\N	LT101	UMA023	L	SSB	WEDNESDAY	12	17:10:00	18:00:00	\N
1377	1B7	\N	LT101	UMA023	L	SSB	WEDNESDAY	12	17:10:00	18:00:00	\N
1141	1B3	\N	LT101	UES102	L	SAT	WEDNESDAY	13	18:00:00	18:50:00	\N
1441	1B8	\N	LT101	UES102	L	SAT	WEDNESDAY	13	18:00:00	18:50:00	\N
1105	1B3	\N	LT101	UPH013	L	LKB	THURSDAY	12	17:10:00	18:00:00	\N
888	1B1	\N	LT103	UES102	L	PKC	FRIDAY	1	08:00:00	08:50:00	\N
270	1D1	\N	LT101	UES102	L	SAT	FRIDAY	12	17:10:00	18:00:00	\N
988	1B2	\N	LT101	UPH013	L	LKB	FRIDAY	13	18:00:00	18:50:00	\N
2956	2H1	\N	F102	BEST-E	L	SVG	MONDAY	1	08:00:00	08:50:00	\N
2611	2E1	\N	D116	UMA302	L	RCH	MONDAY	2	08:50:00	09:40:00	\N
2905	2I1	\N	F103	UCS321	L	KV	MONDAY	2	08:50:00	09:40:00	\N
2714	2O1	\N	B304	UNC501	L	DGS	MONDAY	2	08:50:00	09:40:00	\N
2560	2S1	\N	B301	UMA301	L	MDL	MONDAY	3	09:40:00	10:30:00	\N
1629	2G1	\N	B303	UBT310	L	SS	MONDAY	3	09:40:00	10:30:00	\N
2440	2F1	\N	F201	UEC612	L	BG	MONDAY	3	09:40:00	10:30:00	\N
3023	2H2	\N	F103	UMA034	L	GDS	MONDAY	4	10:30:00	11:20:00	\N
1690	2A1	\N	E302	UES012	L	BCM	MONDAY	4	10:30:00	11:20:00	\N
2811	2O3	\N	B305	UNC501	L	MJS	MONDAY	4	10:30:00	11:20:00	\N
1727	2B1	\N	F104	UCE310	L	SJS	MONDAY	5	11:20:00	12:10:00	\N
3029	2H2	\N	F103	BEST-E	L	GGS	MONDAY	6	12:10:00	13:00:00	\N
1738	2B1	\N	F104	UCE312	L	SHG	TUESDAY	4	10:30:00	11:20:00	\N
2461	2F1	\N	F201	UCS321	L	VKM	TUESDAY	6	12:10:00	13:00:00	\N
1616	2J1	\N	E307	UBM009	L	DBD	TUESDAY	9	14:40:00	15:30:00	\N
2937	2I1	\N	F103	BEST-S	L	JS	WEDNESDAY	4	10:30:00	11:20:00	\N
2592	2S1	\N	B301	ULC301	L	ADG	WEDNESDAY	5	11:20:00	12:10:00	\N
2507	2F2	\N	F202	UCS321	L	VKM	WEDNESDAY	5	11:20:00	12:10:00	\N
2653	2E1	\N	D116	UEI408	L	VS	WEDNESDAY	6	12:10:00	13:00:00	\N
2943	2I1	\N	CAD-1 LAB	BEST-E	L	MDS	WEDNESDAY	8	13:50:00	14:40:00	\N
1680	2U1	\N	LP109	UCC305	L	SHR	WEDNESDAY	8	13:50:00	14:40:00	\N
3035	2H2	\N	CAD-2 LAB	BEST-E	L	MOM	THURSDAY	3	09:40:00	10:30:00	\N
2778	2O2	\N	B304	UCS321	L	SMV	THURSDAY	4	10:30:00	11:20:00	\N
2869	2V1	\N	B302	UCS321	L	ARN	THURSDAY	5	11:20:00	12:10:00	\N
1736	2B1	\N	F104	UMA035	L	SJK	THURSDAY	6	12:10:00	13:00:00	\N
3014	2H2	\N	CAD-1 LAB	BEST-E	L	NK	FRIDAY	5	11:20:00	12:10:00	\N
1931	2C3	\N	LT301	UCS301	L	KAP	MONDAY	1	08:00:00	08:50:00	\N
2142	2C7	\N	LT302	UTA018	L	SBH	MONDAY	1	08:00:00	08:50:00	\N
2337	2Q2	\N	LT303	UCS303	L	JDN	MONDAY	1	08:00:00	08:50:00	\N
2207	2C8	\N	E205	UCS303	L	YAD	MONDAY	3	09:40:00	10:30:00	\N
1993	2C4	\N	LT301	UMA021	L	MER	MONDAY	5	11:20:00	12:10:00	\N
2288	2Q1	\N	LT401	UMA021	L	BHU	MONDAY	5	11:20:00	12:10:00	\N
1883	2C2	\N	LT403	UCS320	L	JPK	MONDAY	7	13:00:00	13:50:00	Alternate Week
2149	2C7	\N	LT402	UCS320	L	ALTERNATE FROM FIRST WEEK	MONDAY	7	13:00:00	13:50:00	Alternate Week
2295	2Q1	\N	LT401	UCS405	L	JAS	MONDAY	10	15:30:00	16:20:00	\N
1854	2C1	\N	LT102	FIRSTW	L	JPK	WEDNESDAY	1	08:00:00	08:50:00	\N
2014	2C4	\N	LT302	UTA018	L	SBH	WEDNESDAY	2	08:50:00	09:40:00	\N
2374	2Q2	\N	LT401	UCS405	L	RVK	WEDNESDAY	2	08:50:00	09:40:00	\N
1965	2C3	\N	LT301	UCS303	L	VAP	WEDNESDAY	3	09:40:00	10:30:00	\N
1791	2R1	\N	LP109	UCTXX1	L	ASM	WEDNESDAY	6	12:10:00	13:00:00	\N
2077	2C5	\N	LT301	UCS301	L	VSH	WEDNESDAY	7	13:00:00	13:50:00	\N
1585	2X2	\N	LT303	UAI301	L	HAR	WEDNESDAY	7	13:00:00	13:50:00	\N
2269	2C8	\N	LT101	UCS301	L	SIK	WEDNESDAY	8	13:50:00	14:40:00	\N
1544	2X1	\N	LT302	UCS303	L	SHD	WEDNESDAY	8	13:50:00	14:40:00	\N
2220	2C8	\N	ACTIVITY SPACE 2	UTA036	L	ACTIVITY SPACE 2	THURSDAY	1	08:00:00	08:50:00	\N
2384	2Q3	\N	LT302	UCS320	L	SAM	FRIDAY	7	13:00:00	13:50:00	Alternate Week
4078	3E1	\N	E102	UEI601	L	GK	MONDAY	2	08:50:00	09:40:00	\N
4447	3H1	\N	F107	UTA025	L	VS	MONDAY	3	09:40:00	10:30:00	\N
3219	3A1	\N	E310	UCH509	L	AC	MONDAY	3	09:40:00	10:30:00	\N
3156	3G1	\N	F208	UBT517	L	BB	MONDAY	3	09:40:00	10:30:00	\N
4159	3O1	\N	B308	UNC503	L	SUR	MONDAY	3	09:40:00	10:30:00	\N
4267	3O3	\N	B309	UNC503	L	RU	MONDAY	3	09:40:00	10:30:00	\N
3925	3F2	\N	F203	UEC513	L	DG	MONDAY	3	09:40:00	10:30:00	\N
4314	3V1	\N	F204	UVD501	L	MA	MONDAY	3	09:40:00	10:30:00	\N
3303	3R1	\N	E106	UCT502	L	SUG	MONDAY	4	10:30:00	11:20:00	\N
4268	3O3	\N	B309	UEC502	L	SNJ	MONDAY	4	10:30:00	11:20:00	\N
4500	3H2	\N	F108	UME718	L	SKM	MONDAY	5	11:20:00	12:10:00	\N
3980	3F3	\N	F202	UEC512	L	SKR	MONDAY	5	11:20:00	12:10:00	\N
3129	3J1	\N	E307	UBM504	L	DM	MONDAY	8	13:50:00	14:40:00	\N
4096	3E1	\N	E102	UEI306	L	ABP	TUESDAY	2	08:50:00	09:40:00	\N
3205	3U1	\N	E303	UCC501	L	RP	TUESDAY	3	09:40:00	10:30:00	\N
3943	3F2	\N	F203	UEC502	L	LKB	TUESDAY	3	09:40:00	10:30:00	\N
4333	3V1	\N	F202	UVD515	L	SP	TUESDAY	9	14:40:00	15:30:00	\N
4196	3O1	\N	B308	UEC716	L	AUS	WEDNESDAY	3	09:40:00	10:30:00	\N
3287	3B1	\N	E103	UCE513	L	HS	WEDNESDAY	5	11:20:00	12:10:00	\N
3986	3F3	\N	F103	UEC513	L	DN	THURSDAY	4	10:30:00	11:20:00	\N
4409	3W1	\N	F107	UML501	L	VPR	THURSDAY	6	12:10:00	13:00:00	\N
4127	3D1	\N	E102	ULC601	L	SKJ	THURSDAY	9	14:40:00	15:30:00	\N
4511	3H2	\N	F108	UME408	L	BJS	THURSDAY	9	14:40:00	15:30:00	\N
3202	3U1	\N	F310	UCC505	L	HAS	THURSDAY	9	14:40:00	15:30:00	\N
4255	3O3	\N	B309	UEC502	L	SNJ	FRIDAY	4	10:30:00	11:20:00	\N
3858	3F1	\N	B309	UEC513	L	GDS	FRIDAY	5	11:20:00	12:10:00	\N
4307	3V1	\N	F208	UEC610	L	AMK1	FRIDAY	6	12:10:00	13:00:00	\N
3395	3C2	\N	LT402	UCS615	L	ANP	MONDAY	1	08:00:00	08:50:00	\N
3482	3C4	\N	LT401	UCS503	L	KML	MONDAY	1	08:00:00	08:50:00	\N
3573	3C6	\N	LT403	UCS510	L	YAD	MONDAY	1	08:00:00	08:50:00	\N
3624	3C7	\N	LT102	UCS503	L	ASB	MONDAY	1	08:00:00	08:50:00	\N
3736	3Q2	\N	LT403	UCS553	L	JAB	MONDAY	3	09:40:00	10:30:00	\N
3598	3C6	\N	LT403	UCS615	L	KPR	TUESDAY	3	09:40:00	10:30:00	\N
3108	3X1	\N	LT402	UAI503	L	ABD	TUESDAY	3	09:40:00	10:30:00	\N
3794	3Q3	\N	LP105	UML501	L	AMR	TUESDAY	5	11:20:00	12:10:00	\N
3420	3C2	\N	LT402	UCS503	L	VJY	TUESDAY	9	14:40:00	15:30:00	\N
3514	3C4	\N	LT403	UCS615	L	ANP	WEDNESDAY	3	09:40:00	10:30:00	\N
3716	3Q1	\N	LT401	UCS553	L	CHN	WEDNESDAY	3	09:40:00	10:30:00	\N
3662	3C7	\N	LT102	UML501	L	RKG	WEDNESDAY	4	10:30:00	11:20:00	\N
3605	3C6	\N	LP104	UCS421	L	DBD	WEDNESDAY	9	14:40:00	15:30:00	\N
3385	3C1	\N	LT102	UCS553	L	MNK	WEDNESDAY	10	15:30:00	16:20:00	\N
3496	3C4	\N	LT303	UCS510	L	MJU	THURSDAY	4	10:30:00	11:20:00	\N
3612	3C7	\N	T106	UCS615	L	ABK	FRIDAY	1	08:00:00	08:50:00	\N
3724	3Q2	\N	LT403	UCS420	L	MMK	FRIDAY	3	09:40:00	10:30:00	\N
4910	4D1	\N	E107	UMA601	L	DM	MONDAY	3	09:40:00	10:30:00	\N
4936	4O1	\N	B307	UEC640	L	HVR	MONDAY	3	09:40:00	10:30:00	\N
4980	4V1	\N	F104	UVD701	L	RS	MONDAY	3	09:40:00	10:30:00	\N
4580	4R1	\N	F201	UCT703	L	IC	MONDAY	5	11:20:00	12:10:00	\N
4828	4F1	\N	B209	UEC720	L	JSK	MONDAY	5	11:20:00	12:10:00	\N
4857	4F2	\N	B209	UEC719	L	AMJ	TUESDAY	3	09:40:00	10:30:00	\N
5042	4W1	\N	F206	URA701	L	RAR	WEDNESDAY	3	09:40:00	10:30:00	\N
4609	4R1	\N	F207	UHU049	L	ANS	WEDNESDAY	3	09:40:00	10:30:00	\N
5036	4W1	\N	F206	UME722	L	TKB	THURSDAY	3	09:40:00	10:30:00	\N
4662	4C2	\N	E104	UHU005	L	RR	MONDAY	3	09:40:00	10:30:00	\N
657	\N	1A5E	C201	UES013	P	\N	WEDNESDAY	1	08:00:00	09:40:00	First Week
658	\N	1A5E	C201	UES013	P	\N	WEDNESDAY	1	08:00:00	09:40:00	Second Week
665	\N	1A6B	H222	UES013	P	\N	FRIDAY	1	08:00:00	09:40:00	Second Week
713	\N	1A6A	L007	UES103	P	SUJ	WEDNESDAY	1	08:00:00	09:40:00	\N
714	\N	1A6B	L008	UES103	P	KNK-RA	WEDNESDAY	1	08:00:00	09:40:00	\N
722	\N	1A7C	L010	UES103	P	VBH-RA	FRIDAY	1	08:00:00	09:40:00	\N
723	\N	1A7D	C201	UES013	P	\N	FRIDAY	1	08:00:00	09:40:00	First Week
767	\N	1A7D	G114	UCB009	P	TA4	WEDNESDAY	1	08:00:00	09:40:00	\N
768	\N	1A7E	G141	UCB009	P	TA30	WEDNESDAY	1	08:00:00	09:40:00	\N
776	\N	1A8A	G114	UCB009	P	TA23	FRIDAY	1	08:00:00	09:40:00	\N
777	\N	1A8B	G141	UCB009	P	TA16	FRIDAY	1	08:00:00	09:40:00	\N
778	\N	1A8C	G253A	UCB009	P	TA18	FRIDAY	1	08:00:00	09:40:00	\N
779	\N	1A8D	L007	UES103	P	GUS	FRIDAY	1	08:00:00	09:40:00	\N
972	\N	1B2B	D102	UES101	P	DLP	FRIDAY	1	08:00:00	09:40:00	\N
973	\N	1B2D	G312	UPH013	P	\N	FRIDAY	1	08:00:00	09:40:00	First Week
974	\N	1B2D	G312	UPH013	P	\N	FRIDAY	1	08:00:00	09:40:00	Second Week
975	\N	1B2E	G310	UPH013	P	\N	FRIDAY	1	08:00:00	09:40:00	First Week
976	\N	1B2E	G310	UPH013	P	\N	FRIDAY	1	08:00:00	09:40:00	Second Week
1008	\N	1B2A	G312	UPH013	P	\N	TUESDAY	1	08:00:00	09:40:00	First Week
1009	\N	1B2A	G312	UPH013	P	\N	TUESDAY	1	08:00:00	09:40:00	Second Week
1010	\N	1B2B	G310	UPH013	P	\N	TUESDAY	1	08:00:00	09:40:00	\N
1056	\N	1B3A	G325	UPH013	P	\N	FRIDAY	1	08:00:00	09:40:00	\N
1126	\N	1B3B	G312	UPH013	P	\N	WEDNESDAY	1	08:00:00	09:40:00	\N
1166	\N	1B4A	B109	UHU003	P	\N	THURSDAY	1	08:00:00	09:40:00	\N
1167	\N	1B4B	G317	UHU003	P	\N	THURSDAY	1	08:00:00	09:40:00	\N
1168	\N	1B4C	B223	UHU003	P	\N	THURSDAY	1	08:00:00	09:40:00	\N
1169	\N	1B4D	C309	UHU003	P	\N	THURSDAY	1	08:00:00	09:40:00	\N
724	\N	1A7D	H222	UES013	P	TA14	FRIDAY	1	08:00:00	09:40:00	Second Week
1057	\N	1B3E	SHOP	UES102	P	\N	FRIDAY	1	08:00:00	09:40:00	Second Week
1415	\N	1B8B	D119	UES101	P	SBJ	TUESDAY	1	08:00:00	09:40:00	\N
1453	\N	1B9D	D119	UES101	P	\N	MONDAY	1	08:00:00	09:40:00	\N
1465	\N	1B9D	G312	UPH013	P	\N	THURSDAY	1	08:00:00	09:40:00	\N
1466	\N	1B9E	G310	UPH013	P	\N	THURSDAY	1	08:00:00	09:40:00	\N
1514	\N	2X1A	L201	UCS303	P	HRM-RA	MONDAY	1	08:00:00	09:40:00	\N
1515	\N	2X1B	L202	UCS303	P	ISR-RA	MONDAY	1	08:00:00	09:40:00	\N
1516	\N	2X1C	L003	UCS301	P	YSH-RA	MONDAY	1	08:00:00	09:40:00	\N
1532	\N	2X1A	L005	UCS301	P	KRK-RA	TUESDAY	1	08:00:00	09:40:00	\N
1542	\N	2X1C	L010	UAI301	P	VRN-CRA	WEDNESDAY	1	08:00:00	09:40:00	\N
1547	\N	2X2D	L201	UCS303	P	NDH	FRIDAY	1	08:00:00	09:40:00	\N
1581	\N	2X2C	L307	UAI302	P	SAK	WEDNESDAY	1	08:00:00	09:40:00	\N
1582	\N	2X2D	L307	UAI302	P	SAK	WEDNESDAY	1	08:00:00	09:40:00	\N
1600	\N	2J1A	H222	UBM031	P	TA14	MONDAY	1	08:00:00	09:40:00	\N
1619	\N	2J1A	BIO PROCEES	UBM003	P	\N	WEDNESDAY	1	08:00:00	09:40:00	\N
1676	\N	2U1A	G203	UMA303	P	TA15	WEDNESDAY	1	08:00:00	09:40:00	\N
1696	\N	2A1B	H108	UCH302	P	JPK	THURSDAY	1	08:00:00	09:40:00	\N
1737	\N	2B1B	D122	UCE308	P	DAS	TUESDAY	1	08:00:00	09:40:00	\N
1743	\N	2B1B	G201	UMA035	P	TA16	WEDNESDAY	1	08:00:00	09:40:00	\N
1744	\N	2B1C	G307	UMA035	P	TA19	WEDNESDAY	1	08:00:00	09:40:00	\N
1778	\N	2R1C	L003	UCT203	P	GYT-RA	TUESDAY	1	08:00:00	09:40:00	\N
1786	\N	2R1B	L430	UCTXX3	P	SHS	WEDNESDAY	1	08:00:00	09:40:00	\N
1794	\N	2C1C	L011	UTA018	P	GUK-RA	FRIDAY	1	08:00:00	09:40:00	\N
1795	\N	2C1D	L208	UTA018	P	\N	FRIDAY	1	08:00:00	09:40:00	\N
1796	\N	2C1E	G203	UMA021	P	TA1	FRIDAY	1	08:00:00	09:40:00	\N
1797	\N	2C1H	G201	UMA021	P	TA2	FRIDAY	1	08:00:00	09:40:00	\N
1825	\N	2C1G	L201	UCS303	P	ABN-RA	THURSDAY	1	08:00:00	09:40:00	\N
1834	\N	2C1B	G204	UMA021	P	TA2	TUESDAY	1	08:00:00	09:40:00	\N
1835	\N	2C1C	L202	UCS303	P	HRM-RA	TUESDAY	1	08:00:00	09:40:00	\N
1836	\N	2C1D	L207	UCS303	P	ISR-RA	TUESDAY	1	08:00:00	09:40:00	\N
1837	\N	2C1E	L206	UTA018	P	GUK-RA	TUESDAY	1	08:00:00	09:40:00	\N
1838	\N	2C1G	G201	UMA021	P	TA3	TUESDAY	1	08:00:00	09:40:00	\N
1868	\N	2C2E	L409	UTA018	P	\N	FRIDAY	1	08:00:00	09:40:00	\N
1879	\N	2C2A	F314	UTA016	P	\N	MONDAY	1	08:00:00	09:40:00	Second Week
1880	\N	2C2B	L011	UTA018	P	YAD-RA	MONDAY	1	08:00:00	09:40:00	\N
1881	\N	2C2C	L207	UCS303	P	MDY-RA	MONDAY	1	08:00:00	09:40:00	\N
1911	\N	2C2A	L202	UCS301	P	BAN-RA	WEDNESDAY	1	08:00:00	09:40:00	\N
1913	\N	2C2B	F314	UTA016	P	\N	WEDNESDAY	1	08:00:00	09:40:00	Second Week
1914	\N	2C2C	L004	UCS301	P	MNP	WEDNESDAY	1	08:00:00	09:40:00	\N
1915	\N	2C2D	L005	UCS301	P	SHU-RA	WEDNESDAY	1	08:00:00	09:40:00	\N
1940	\N	2C3D	L207	UCS303	P	PRC-RA	THURSDAY	1	08:00:00	09:40:00	\N
1950	\N	2C3E	L004	UCS301	P	SNH-RA	TUESDAY	1	08:00:00	09:40:00	\N
1961	\N	2C3A	L201	UCS303	P	ISR-RA	WEDNESDAY	1	08:00:00	09:40:00	\N
1962	\N	2C3C	L011	UTA018	P	\N	WEDNESDAY	1	08:00:00	09:40:00	\N
1963	\N	2C3E	L208	UTA018	P	\N	WEDNESDAY	1	08:00:00	09:40:00	\N
1976	\N	2C4C	C212	UTA016	P	\N	FRIDAY	1	08:00:00	09:40:00	First Week
1990	\N	2C4B	B204	UTA016	P	\N	MONDAY	1	08:00:00	09:40:00	First Week
2062	\N	2C5B	L201	UCS303	P	MDY-RA	TUESDAY	1	08:00:00	09:40:00	\N
2063	\N	2C5D	C212	UTA016	P	\N	TUESDAY	1	08:00:00	09:40:00	First Week
2082	\N	2C6E	L209	UCS303	P	ABN-RA	FRIDAY	1	08:00:00	09:40:00	\N
2095	\N	2C6A	G203	UMA021	P	TA13	MONDAY	1	08:00:00	09:40:00	\N
2096	\N	2C6B	L208	UTA018	P	PTK-RA	MONDAY	1	08:00:00	09:40:00	\N
2097	\N	2C6C	G204	UMA021	P	TA26	MONDAY	1	08:00:00	09:40:00	\N
2098	\N	2C6D	L004	UCS301	P	SUB	MONDAY	1	08:00:00	09:40:00	\N
2099	\N	2C6E	C212	UTA016	P	\N	MONDAY	1	08:00:00	09:40:00	First Week
2107	\N	2C6A	B204	UTA016	P	\N	THURSDAY	1	08:00:00	09:40:00	First Week
2109	\N	2C6B	C212	UTA016	P	\N	THURSDAY	1	08:00:00	09:40:00	First Week
2111	\N	2C6C	L202	UCS303	P	ABD	THURSDAY	1	08:00:00	09:40:00	\N
2112	\N	2C6E	L004	UCS301	P	MNP	THURSDAY	1	08:00:00	09:40:00	\N
2133	\N	2C7C	L003	UCS301	P	ANK-RA	FRIDAY	1	08:00:00	09:40:00	\N
2134	\N	2C7E	L202	UCS303	P	MDP-RA	FRIDAY	1	08:00:00	09:40:00	\N
2172	\N	2C7C	B204	UTA016	P	\N	WEDNESDAY	1	08:00:00	09:40:00	First Week
2184	\N	2 TCD	W123	UES017	P	GDS	FRIDAY	1	08:00:00	09:40:00	\N
2186	\N	2 UNSW	F315	UTA016	P	\N	FRIDAY	1	08:00:00	09:40:00	Second Week
2216	\N	2C8A	L206	UCS303	P	BAN-RA	THURSDAY	1	08:00:00	09:40:00	\N
2217	\N	2Q4A	G201	UMA021	P	TA14	THURSDAY	1	08:00:00	09:40:00	\N
2218	\N	2Q4B	L003	UTA018	P	MADHU YADA	THURSDAY	1	08:00:00	09:40:00	\N
2233	\N	2 UNSW	G307	UMA021	P	\N	TUESDAY	1	08:00:00	09:40:00	\N
2235	\N	2Q4A	F315	UTA016	P	\N	TUESDAY	1	08:00:00	09:40:00	Second Week
1991	\N	2C4B	F314	UTA016	P	DKS	MONDAY	1	08:00:00	09:40:00	Second Week
2100	\N	2C6E	F315	UTA016	P	AMG	MONDAY	1	08:00:00	09:40:00	Second Week
2064	\N	2C5D	F315	UTA016	P	GTS	TUESDAY	1	08:00:00	09:40:00	Second Week
2234	\N	2Q4A	F315	UTA016	P	GTS	TUESDAY	1	08:00:00	09:40:00	First Week
1912	\N	2C2B	F314	UTA016	P	APS	WEDNESDAY	1	08:00:00	09:40:00	First Week
2173	\N	2C7C	F314	UTA016	P	APS	WEDNESDAY	1	08:00:00	09:40:00	Second Week
2108	\N	2C6A	F314	UTA016	P	SPS	THURSDAY	1	08:00:00	09:40:00	Second Week
2256	\N	2Q4B	C212	UTA016	P	\N	WEDNESDAY	1	08:00:00	09:40:00	Second Week
1583	\N	2X2E	F303	UTA016	P	\N	WEDNESDAY	1	08:00:00	09:40:00	Second Week
2110	\N	2C6B	F315	UTA016	P	SDS	THURSDAY	1	08:00:00	09:40:00	Second Week
1977	\N	2C4C	F315	UTA016	P	SUD	FRIDAY	1	08:00:00	09:40:00	Second Week
2277	\N	2Q1B	B204	UTA016	P	\N	FRIDAY	1	08:00:00	09:40:00	First Week
2279	\N	2Q1C	L005	UCS301	P	GYT-RA	FRIDAY	1	08:00:00	09:40:00	\N
2280	\N	2Q1D	L004	UCS301	P	PKV-CRA	FRIDAY	1	08:00:00	09:40:00	\N
2286	\N	2Q1E	L005	UCS301	P	SNH-RA	MONDAY	1	08:00:00	09:40:00	\N
2304	\N	2Q1C	L011	UTA018	P	\N	TUESDAY	1	08:00:00	09:40:00	\N
2305	\N	2Q1D	L208	UTA018	P	YAD-RA	TUESDAY	1	08:00:00	09:40:00	\N
2330	\N	2Q2A	G307	UMA021	P	VK	FRIDAY	1	08:00:00	09:40:00	\N
2331	\N	2Q2B	G309	UMA021	P	TA31	FRIDAY	1	08:00:00	09:40:00	\N
2350	\N	2Q2A	F314	UTA016	P	\N	THURSDAY	1	08:00:00	09:40:00	Second Week
2352	\N	2Q2B	F315	UTA016	P	\N	THURSDAY	1	08:00:00	09:40:00	Second Week
2353	\N	2Q2C	L005	UCS301	P	DKA-RA	THURSDAY	1	08:00:00	09:40:00	\N
2354	\N	2Q2D	L011	UTA018	P	\N	THURSDAY	1	08:00:00	09:40:00	\N
2355	\N	2Q2E	L208	UTA018	P	HSP	THURSDAY	1	08:00:00	09:40:00	\N
2383	\N	2Q3E	F314	UTA016	P	\N	FRIDAY	1	08:00:00	09:40:00	Second Week
2389	\N	2Q3B	G307	UMA021	P	\N	MONDAY	1	08:00:00	09:40:00	\N
2466	\N	2F1A	G321	UES012	P	\N	WEDNESDAY	1	08:00:00	09:40:00	\N
2467	\N	2F1B	G204	UMA035	P	\N	WEDNESDAY	1	08:00:00	09:40:00	\N
2559	\N	2S1B	B211	UES301	P	TA16	MONDAY	1	08:00:00	09:40:00	\N
2581	\N	2S1C	B211	UES301	P	TA16	TUESDAY	1	08:00:00	09:40:00	\N
2605	\N	2E1C	D206B	UES034	P	TA5	FRIDAY	1	08:00:00	09:40:00	\N
2606	\N	2E1D	B211	UEI408	P	TA2	FRIDAY	1	08:00:00	09:40:00	\N
2646	\N	2E1B	B216	UTA030	P	\N	WEDNESDAY	1	08:00:00	09:40:00	First Week
2692	\N	2D1B	L101	UTA030	P	\N	WEDNESDAY	1	08:00:00	09:40:00	Second Week
2704	\N	2O1B	C327	UNC302	P	TSP	FRIDAY	1	08:00:00	09:40:00	\N
2763	\N	2O2C	C334	UEC304	P	\N	MONDAY	1	08:00:00	09:40:00	\N
2795	\N	2O2E	C327	UNC302	P	ANS	WEDNESDAY	1	08:00:00	09:40:00	\N
2816	\N	2O3C	C328	UNC401	P	\N	THURSDAY	1	08:00:00	09:40:00	\N
2853	\N	2V1D	B105	UVD301	P	\N	MONDAY	1	08:00:00	09:40:00	\N
2866	\N	2V1B	G203	UMA035	P	TA16	THURSDAY	1	08:00:00	09:40:00	\N
2892	\N	2I1A	L008	UTA018	P	\N	FRIDAY	1	08:00:00	09:40:00	\N
2923	\N	2I1A	\N	UMT306	P	RAR	TUESDAY	1	08:00:00	09:40:00	\N
2949	\N	2H1B	CAD-1 LAB	BEST	P	MBD	FRIDAY	1	08:00:00	09:40:00	First Week
2950	\N	2H1B	CAD-1 LAB	BEST	P	RSJ	FRIDAY	1	08:00:00	09:40:00	Second Week
2989	\N	2H1A	H108	UME309	P	\N	WEDNESDAY	1	08:00:00	09:40:00	Second Week
2991	\N	2H1B	\N	BEST-E	P	\N	WEDNESDAY	1	08:00:00	09:40:00	Second Week
3018	\N	2H2C	G309	UMA034	P	TA24	MONDAY	1	08:00:00	09:40:00	\N
3019	\N	2W1A	CAD-1	UMT404	P	SFL	MONDAY	1	08:00:00	09:40:00	\N
3020	\N	2W1B	CAD-2	UMT404	P	RKR	MONDAY	1	08:00:00	09:40:00	\N
3064	\N	2H2B	H108	UME309	P	KRC	WEDNESDAY	1	08:00:00	09:40:00	\N
3081	\N	3X1A	L312	UAI502	P	ARN	FRIDAY	1	08:00:00	09:40:00	\N
3082	\N	3X1E	L430	UAI501	P	\N	FRIDAY	1	08:00:00	09:40:00	\N
3106	\N	3X1A	LP108	UCS551	P	\N	TUESDAY	1	08:00:00	09:40:00	\N
3114	\N	3X1B	L501	UCS503	P	ANU-RA	WEDNESDAY	1	08:00:00	09:40:00	\N
3186	\N	3U1A	E310	UTA025	P	\N	FRIDAY	1	08:00:00	09:40:00	\N
3403	\N	3C2A	L409	UCS615	P	PRK-RA	THURSDAY	1	08:00:00	09:40:00	\N
3415	\N	3C2D	L313	UML501	P	MHK	TUESDAY	1	08:00:00	09:40:00	\N
3439	\N	3C3A	L104	UCS503	P	PRM-RA	MONDAY	1	08:00:00	09:40:00	\N
3440	\N	3C3B	L105	UCS503	P	JEE-RA	MONDAY	1	08:00:00	09:40:00	\N
3441	\N	3C3C	L103	UCS553	P	NIK-RA	MONDAY	1	08:00:00	09:40:00	\N
3448	\N	3C3D	L313	UML501	P	SHW-RA	THURSDAY	1	08:00:00	09:40:00	\N
3491	\N	3C4A	L103	UCS553	P	JAB	THURSDAY	1	08:00:00	09:40:00	\N
3492	\N	3C4C	L408	UCS615	P	KML-RA	THURSDAY	1	08:00:00	09:40:00	\N
3493	\N	3C4D	L401	UCS553	P	SUR	THURSDAY	1	08:00:00	09:40:00	\N
3494	\N	3C4E	L402	UCS553	P	\N	THURSDAY	1	08:00:00	09:40:00	\N
3521	\N	3C5B	L402	UCS553	P	KNP-RA	FRIDAY	1	08:00:00	09:40:00	\N
3522	\N	3C5C	L501	UCS503	P	PRM-RA	FRIDAY	1	08:00:00	09:40:00	\N
3523	\N	3C5D	L102	UCS553	P	CHC-RA	FRIDAY	1	08:00:00	09:40:00	\N
3530	\N	3C5A	L313	UML501	P	HJS-RA	MONDAY	1	08:00:00	09:40:00	\N
3531	\N	3C5B	L301	UML501	P	ABY-RA	MONDAY	1	08:00:00	09:40:00	\N
3532	\N	3C5C	L408	UCS615	P	MNV-RA	MONDAY	1	08:00:00	09:40:00	\N
3533	\N	3C5D	L409	UCS615	P	GAU-RA	MONDAY	1	08:00:00	09:40:00	\N
3534	\N	3C5E	L308	UML501	P	AMR-RA	MONDAY	1	08:00:00	09:40:00	\N
3547	\N	3C5D	L105	UCS503	P	JEE-RA	TUESDAY	1	08:00:00	09:40:00	\N
3548	\N	3C5E	L104	UCS503	P	NIT-RA	TUESDAY	1	08:00:00	09:40:00	\N
3557	\N	3C5A	L106	UCS537	P	GS	WEDNESDAY	1	08:00:00	09:40:00	\N
3583	\N	3C6A	L102	UCS553	P	SAU	THURSDAY	1	08:00:00	09:40:00	\N
3584	\N	3C6B	L501	UCS503	P	DAM-RA	THURSDAY	1	08:00:00	09:40:00	\N
3593	\N	3C6A	L408	UCS615	P	GAU-RA	TUESDAY	1	08:00:00	09:40:00	\N
3594	\N	3C6B	L102	UCS553	P	NRA-RA	TUESDAY	1	08:00:00	09:40:00	\N
3595	\N	3C6C	L401	UCS553	P	DIM-RA	TUESDAY	1	08:00:00	09:40:00	\N
3596	\N	3C6D	L501	UCS503	P	DAM-RA	TUESDAY	1	08:00:00	09:40:00	\N
3597	\N	3C6E	L409	UCS615	P	MNV-RA	TUESDAY	1	08:00:00	09:40:00	\N
3602	\N	3C6A	L106	UCS537	P	GS	WEDNESDAY	1	08:00:00	09:40:00	\N
3636	\N	3C7A	L104	UCS503	P	SAN-RA	THURSDAY	1	08:00:00	09:40:00	\N
2691	\N	2D1B	L101	UTA030	P	SAS-RA	WEDNESDAY	1	08:00:00	09:40:00	First Week
2988	\N	2H1A	FM	UME309	P	HPS	WEDNESDAY	1	08:00:00	09:40:00	First Week
2990	\N	2H1B	\N	BEST-E	P	SVG	WEDNESDAY	1	08:00:00	09:40:00	First Week
2349	\N	2Q2A	F314	UTA016	P	SPS	THURSDAY	1	08:00:00	09:40:00	First Week
2351	\N	2Q2B	F315	UTA016	P	SDS	THURSDAY	1	08:00:00	09:40:00	First Week
2278	\N	2Q1B	F314	UTA016	P	AA	FRIDAY	1	08:00:00	09:40:00	Second Week
2382	\N	2Q3E	F314	UTA016	P	AA	FRIDAY	1	08:00:00	09:40:00	First Week
3637	\N	3C7B	L312	UML501	P	KUA-RA	THURSDAY	1	08:00:00	09:40:00	\N
3638	\N	3C7C	L105	UCS503	P	ABH-RA	THURSDAY	1	08:00:00	09:40:00	\N
3657	\N	3C7A	L106	UCS537	P	GS	WEDNESDAY	1	08:00:00	09:40:00	\N
3676	\N	3Q1B	L301	UCS420	P	AKN-RA	FRIDAY	1	08:00:00	09:40:00	\N
3677	\N	3Q1C	L308	UML501	P	AKS-RA	FRIDAY	1	08:00:00	09:40:00	\N
3678	\N	3Q1D	L307	UML501	P	SHW-RA	FRIDAY	1	08:00:00	09:40:00	\N
3679	\N	3Q1E	L313	UML501	P	DPK-RA	FRIDAY	1	08:00:00	09:40:00	\N
3685	\N	3Q1B	L009	UML501	P	SHK-RA	MONDAY	1	08:00:00	09:40:00	\N
3686	\N	3Q1E	L501	UCS503	P	SKH-RA	MONDAY	1	08:00:00	09:40:00	\N
3712	\N	3Q1B	L401	UCS553	P	SOR	WEDNESDAY	1	08:00:00	09:40:00	\N
3713	\N	3Q1C	L104	UCS503	P	SKH-RA	WEDNESDAY	1	08:00:00	09:40:00	\N
3714	\N	3Q1D	L105	UCS503	P	ABH-RA	WEDNESDAY	1	08:00:00	09:40:00	\N
3715	\N	3Q1E	L301	UCS420	P	JSC-RA	WEDNESDAY	1	08:00:00	09:40:00	\N
3732	\N	3Q2A	L301	UCS420	P	ANY-RA	MONDAY	1	08:00:00	09:40:00	\N
3733	\N	3Q2C	L102	UCS553	P	NRD-RA	MONDAY	1	08:00:00	09:40:00	\N
3734	\N	3Q2D	L401	UCS553	P	KAK-RA	MONDAY	1	08:00:00	09:40:00	\N
3735	\N	3Q2E	L402	UCS553	P	DIM-RA	MONDAY	1	08:00:00	09:40:00	\N
3758	\N	3Q2A	\N	UMC513	P	\N	WEDNESDAY	1	08:00:00	09:40:00	\N
3766	\N	3Q3A	L104	UCS503	P	ANU-RA	FRIDAY	1	08:00:00	09:40:00	\N
3767	\N	3Q3B	L009	UML501	P	ARUA-RA	FRIDAY	1	08:00:00	09:40:00	\N
3768	\N	3Q3C	L105	UCS503	P	HDK-RA	FRIDAY	1	08:00:00	09:40:00	\N
3769	\N	3Q3E	L401	UCS553	P	NRD-RA	FRIDAY	1	08:00:00	09:40:00	\N
3812	\N	3Q4A	LP108	UCS551	P	\N	TUESDAY	1	08:00:00	09:40:00	\N
3833	\N	3P1B	L103	UCS553	P	NIK-RA	TUESDAY	1	08:00:00	09:40:00	\N
3834	\N	3P1C	L209	UCS420	P	JSC-RA	TUESDAY	1	08:00:00	09:40:00	\N
3835	\N	3P1D	L301	UCS420	P	ANY-RA	TUESDAY	1	08:00:00	09:40:00	\N
3899	\N	3F1A	C221	UEC521	P	SSK	WEDNESDAY	1	08:00:00	09:40:00	\N
3924	\N	3F2B	C203	UEC502	P	RAA	MONDAY	1	08:00:00	09:40:00	\N
3942	\N	3F2B	B214	UEC519	P	\N	TUESDAY	1	08:00:00	09:40:00	\N
3992	\N	3F3A	C202	UEC513	P	\N	TUESDAY	1	08:00:00	09:40:00	\N
4015	\N	3S1C	C323	ULC501	P	TA9	FRIDAY	1	08:00:00	09:40:00	\N
4016	\N	3S1D	C113	UEE512	P	TA1	FRIDAY	1	08:00:00	09:40:00	\N
4017	\N	3S1E	C217	UEE508	P	TA13	FRIDAY	1	08:00:00	09:40:00	\N
4148	\N	3O1B	C332	UNC501	P	KUA-RA	FRIDAY	1	08:00:00	09:40:00	\N
4149	\N	3O1C	C333	UNC503	P	\N	FRIDAY	1	08:00:00	09:40:00	\N
4158	\N	3O1A	C328	UNC514	P	SUR	MONDAY	1	08:00:00	09:40:00	\N
4209	\N	3O2A	C328	UNC514	P	SUR	MONDAY	1	08:00:00	09:40:00	\N
4238	\N	3O2A	B305	UEC523	P	VKM	WEDNESDAY	1	08:00:00	09:40:00	\N
4252	\N	3O3A	B309	UEC523	P	\N	FRIDAY	1	08:00:00	09:40:00	\N
4264	\N	3O3A	C332	UNC501	P	MJS	MONDAY	1	08:00:00	09:40:00	\N
4265	\N	3O3C	C327	UNC501	P	ABN-RA	MONDAY	1	08:00:00	09:40:00	\N
4266	\N	3O3D	C202	UEC716	P	SUJ	MONDAY	1	08:00:00	09:40:00	\N
4274	\N	3O3B	C332	UNC501	P	ABH-RA	THURSDAY	1	08:00:00	09:40:00	\N
4275	\N	3O3C	C203	UEC502	P	\N	THURSDAY	1	08:00:00	09:40:00	\N
4276	\N	3O3D	C333	UNC503	P	\N	THURSDAY	1	08:00:00	09:40:00	\N
4312	\N	3V1A	C221	UVD515	P	SP	MONDAY	1	08:00:00	09:40:00	\N
4313	\N	3V1C	C333	UNC503	P	\N	MONDAY	1	08:00:00	09:40:00	\N
4322	\N	3V1C	C221	UVD515	P	SP	THURSDAY	1	08:00:00	09:40:00	\N
4351	\N	3I1A	L101	UTA024	P	\N	FRIDAY	1	08:00:00	09:40:00	Second Week
4352	\N	3I1C	E310	UTA025	P	\N	FRIDAY	1	08:00:00	09:40:00	\N
4364	\N	3I1A	B302	UMT521	P	\N	MONDAY	1	08:00:00	09:40:00	\N
4378	\N	3I1B	L101	UTA024	P	APC	TUESDAY	1	08:00:00	09:40:00	Second Week
4387	\N	3I1C	W121	UME511	P	GTS	WEDNESDAY	1	08:00:00	09:40:00	\N
4417	\N	3W1A	H107	UML501	P	VPR	TUESDAY	1	08:00:00	09:40:00	\N
4437	\N	3H1A	B216	UTA024	P	\N	FRIDAY	1	08:00:00	09:40:00	First Week
4468	\N	3H1B	B216	UTA024	P	\N	TUESDAY	1	08:00:00	09:40:00	First Week
4469	\N	3H1B	B216	UTA024	P	SAS	TUESDAY	1	08:00:00	09:40:00	Second Week
4470	\N	3H1C	H106	UME718	P	SDS	TUESDAY	1	08:00:00	09:40:00	\N
4516	\N	3H2C	H106	UME718	P	SDS	TUESDAY	1	08:00:00	09:40:00	\N
4597	\N	4R1C	L002	UCT703	P	PRM-RA	TUESDAY	1	08:00:00	09:40:00	\N
4616	\N	4C1C	L106	UCS802	P	GUS-RA	FRIDAY	1	08:00:00	09:40:00	\N
4617	\N	4C1D	L107	UCS802	P	ARS-RA	FRIDAY	1	08:00:00	09:40:00	\N
4619	\N	4C1H	F304	UHU005	P	\N	MONDAY	1	08:00:00	09:40:00	\N
4630	\N	4C1E	L106	UCS802	P	RSD-RA	THURSDAY	1	08:00:00	09:40:00	\N
4631	\N	4C1F	L107	UCS802	P	JPK	THURSDAY	1	08:00:00	09:40:00	\N
4648	\N	4C1I	F304	UHU005	P	\N	WEDNESDAY	1	08:00:00	09:40:00	\N
4656	\N	4C2F	F304	UHU005	P	\N	FRIDAY	1	08:00:00	09:40:00	\N
4660	\N	4C2E	L106	UCS802	P	REG-RA	MONDAY	1	08:00:00	09:40:00	\N
4661	\N	4C2F	L107	UCS802	P	RSD-RA	MONDAY	1	08:00:00	09:40:00	\N
4671	\N	4C2D	F304	UHU005	P	\N	THURSDAY	1	08:00:00	09:40:00	\N
4677	\N	4C2C	F304	UHU005	P	\N	TUESDAY	1	08:00:00	09:40:00	\N
4678	\N	4C2I	L106	UCS802	P	REG-RA	TUESDAY	1	08:00:00	09:40:00	\N
4679	\N	4C2Z	L107	UCS802	P	JPK	TUESDAY	1	08:00:00	09:40:00	\N
4698	\N	4C3G	E205	UHU003	P	\N	FRIDAY	1	08:00:00	09:40:00	\N
4703	\N	4C3A	E205	UHU005	P	\N	MONDAY	1	08:00:00	09:40:00	\N
4709	\N	4C3E	E205	UHU005	P	\N	THURSDAY	1	08:00:00	09:40:00	\N
4710	\N	4C3Z	T106	UHU005	P	\N	THURSDAY	1	08:00:00	09:40:00	\N
4753	\N	4C4A	E205	UHU005	P	\N	TUESDAY	1	08:00:00	09:40:00	\N
4798	\N	4Q2A	L429	UCS802	P	RTA-RA	FRIDAY	1	08:00:00	09:40:00	\N
4799	\N	4Q2E	L002	UCS802	P	SKH	FRIDAY	1	08:00:00	09:40:00	\N
4438	\N	3H1A	L101	UTA024	P	SAS-RA	FRIDAY	1	08:00:00	09:40:00	Second Week
4350	\N	3I1A	L101	UTA024	P	SAS-RA	FRIDAY	1	08:00:00	09:40:00	First Week
4824	\N	4Q2H	L429	UCS802	P	RTA-RA	WEDNESDAY	1	08:00:00	09:40:00	\N
4865	\N	4S1B	C113	ULC603	P	TA10	MONDAY	1	08:00:00	09:40:00	\N
4954	\N	4O1A	C202	UEC735	P	DVG	WEDNESDAY	1	08:00:00	09:40:00	\N
4955	\N	4O1F	C202	UEC735	P	DVG	WEDNESDAY	1	08:00:00	09:40:00	\N
4996	\N	4I1A	D101	UME722	P	JPT	FRIDAY	1	08:00:00	09:40:00	\N
5008	\N	4I1B	C113	UME708	P	SJ	THURSDAY	1	08:00:00	09:40:00	\N
5014	\N	4I1C	D101	UME722	P	VDS	TUESDAY	1	08:00:00	09:40:00	\N
5021	\N	4I1A	L107	UCS668	P	JAB	WEDNESDAY	1	08:00:00	09:40:00	\N
5022	\N	4I1B	L102	UCS668	P	SHI-CRA	WEDNESDAY	1	08:00:00	09:40:00	\N
5039	\N	4W1A	D102	URA701	P	RAW	TUESDAY	1	08:00:00	09:40:00	\N
5041	\N	4W1C	D101	UME722	P	SNP	WEDNESDAY	1	08:00:00	09:40:00	\N
5051	\N	4H1A	L103	UCS671	P	HMG	FRIDAY	1	08:00:00	09:40:00	\N
5055	\N	4H1A	B302	URA731	P	\N	MONDAY	1	08:00:00	09:40:00	\N
5063	\N	4H1A	BAJAJ	URA741	P	PKW	THURSDAY	1	08:00:00	09:40:00	\N
5079	\N	4H2A	L302	UCS671	P	ABP-RA	FRIDAY	1	08:00:00	09:40:00	\N
467	\N	1A2G	G114	UCB009	P	MNC	WEDNESDAY	3	09:40:00	11:20:00	\N
468	\N	1A2H	G141	UCB009	P	TA51	WEDNESDAY	3	09:40:00	11:20:00	\N
488	\N	1A3B	C201	UES013	P	\N	MONDAY	3	09:40:00	11:20:00	First Week
514	\N	1A3A	G114	UCB009	P	TA21	TUESDAY	3	09:40:00	11:20:00	\N
536	\N	1A3G	L007	UES103	P	CHP	WEDNESDAY	3	09:40:00	11:20:00	\N
537	\N	1A3H	L008	UES103	P	SND	WEDNESDAY	3	09:40:00	11:20:00	\N
568	\N	1A4A	L007	UES103	P	SUJ	THURSDAY	3	09:40:00	11:20:00	\N
569	\N	1A4B	L008	UES103	P	BDK-RA	THURSDAY	3	09:40:00	11:20:00	\N
570	\N	1A4C	L010	UES103	P	ISH-RA	THURSDAY	3	09:40:00	11:20:00	\N
571	\N	1A4D	G114	UCB009	P	TA13	THURSDAY	3	09:40:00	11:20:00	\N
572	\N	1A4E	G141	UCB009	P	TA24	THURSDAY	3	09:40:00	11:20:00	\N
715	\N	1A6B	G253A	UCB009	P	TA21	WEDNESDAY	3	09:40:00	11:20:00	\N
935	\N	1B1A	B109	UHU003	P	EF	TUESDAY	3	09:40:00	11:20:00	\N
936	\N	1B1B	G317	UHU003	P	SAL	TUESDAY	3	09:40:00	11:20:00	\N
937	\N	1B1C	B223	UHU003	P	\N	TUESDAY	3	09:40:00	11:20:00	\N
1016	\N	1B2C	G312	UPH013	P	\N	TUESDAY	3	09:40:00	11:20:00	\N
1018	\N	1B2F	G325	UPH013	P	\N	TUESDAY	3	09:40:00	11:20:00	\N
1019	\N	1B2G	CAD3	UES101	P	RKY	TUESDAY	3	09:40:00	11:20:00	\N
1064	\N	1B3G	D119	UES101	P	\N	FRIDAY	3	09:40:00	11:20:00	\N
1065	\N	1B3H	C309	UHU003	P	NSD	FRIDAY	3	09:40:00	11:20:00	\N
1075	\N	1B3F	MED CAD	UES101	P	\N	MONDAY	3	09:40:00	11:20:00	\N
1217	\N	1B5B	G312	UPH013	P	\N	MONDAY	3	09:40:00	11:20:00	\N
1218	\N	1B5C	G310	UPH013	P	\N	MONDAY	3	09:40:00	11:20:00	\N
1231	\N	1B5D	G312	UPH013	P	\N	THURSDAY	3	09:40:00	11:20:00	\N
1248	\N	1B5A	B109	UHU003	P	SHS	WEDNESDAY	3	09:40:00	11:20:00	\N
1249	\N	1B5B	G317	UHU003	P	PA	WEDNESDAY	3	09:40:00	11:20:00	\N
1250	\N	1B5C	B223	UHU003	P	\N	WEDNESDAY	3	09:40:00	11:20:00	\N
1251	\N	1B5D	C309	UHU003	P	NSD	WEDNESDAY	3	09:40:00	11:20:00	\N
1252	\N	1B5E	G312	UPH013	P	\N	WEDNESDAY	3	09:40:00	11:20:00	\N
1268	\N	1B6A	G317	UHU003	P	\N	MONDAY	3	09:40:00	11:20:00	\N
1269	\N	1B6B	B223	UHU003	P	DKS	MONDAY	3	09:40:00	11:20:00	\N
1270	\N	1B6C	C309	UHU003	P	\N	MONDAY	3	09:40:00	11:20:00	\N
1370	\N	1B7C	G325	UPH013	P	\N	WEDNESDAY	3	09:40:00	11:20:00	\N
1371	\N	1B7D	G310	UPH013	P	\N	WEDNESDAY	3	09:40:00	11:20:00	\N
1507	\N	2X1B	L209	UAI301	P	VRN-CRA	FRIDAY	3	09:40:00	11:20:00	\N
1508	\N	2X1C	L307	UAI302	P	SAK	FRIDAY	3	09:40:00	11:20:00	\N
1509	\N	2X1D	G204	UMA021	P	TA33	FRIDAY	3	09:40:00	11:20:00	\N
1524	\N	2X1A	F315	UTA016	P	\N	THURSDAY	3	09:40:00	11:20:00	Second Week
1548	\N	2X2C	L206	UCS303	P	PRC-RA	FRIDAY	3	09:40:00	11:20:00	\N
1549	\N	2X2E	L003	UAI301	P	VIBHUTI SH	FRIDAY	3	09:40:00	11:20:00	\N
1614	\N	2J1A	C324	UBM024	P	DBM	TUESDAY	3	09:40:00	11:20:00	\N
1620	\N	2J1A	C324	UBM024	P	DBM	WEDNESDAY	3	09:40:00	11:20:00	\N
1947	\N	2C3E	B204	UTA016	P	\N	THURSDAY	3	09:40:00	11:20:00	First Week
1951	\N	2C3D	G204	UMA021	P	TA9	TUESDAY	3	09:40:00	11:20:00	\N
1978	\N	2C4A	L208	UTA018	P	SES	FRIDAY	3	09:40:00	11:20:00	\N
2009	\N	2C4C	L207	UCS303	P	MDP-RA	TUESDAY	3	09:40:00	11:20:00	\N
2044	\N	2C5C	L004	UCS301	P	RMT	MONDAY	3	09:40:00	11:20:00	\N
2045	\N	2C5D	L005	UCS301	P	SIK	MONDAY	3	09:40:00	11:20:00	\N
2401	\N	2Q3D	L004	UCS301	P	SUG	THURSDAY	3	09:40:00	11:20:00	\N
2413	\N	2Q3D	L201	UCS303	P	ABD	TUESDAY	3	09:40:00	11:20:00	\N
487	\N	1A3A	H221	UES013	P	SS	MONDAY	3	09:40:00	11:20:00	Second Week
489	\N	1A3B	H222	UES013	P	NIN	MONDAY	3	09:40:00	11:20:00	Second Week
463	\N	1A2E	H221	UES013	P	PAW	WEDNESDAY	3	09:40:00	11:20:00	First Week
464	\N	1A2E	B105	UES013	P	MFD	WEDNESDAY	3	09:40:00	11:20:00	Second Week
465	\N	1A2F	H222	UES013	P	TA4	WEDNESDAY	3	09:40:00	11:20:00	First Week
466	\N	1A2F	C201	UES013	P	AMK2	WEDNESDAY	3	09:40:00	11:20:00	Second Week
532	\N	1A3C	B105	UES013	P	MFD	WEDNESDAY	3	09:40:00	11:20:00	First Week
533	\N	1A3C	H221	UES013	P	PAW	WEDNESDAY	3	09:40:00	11:20:00	Second Week
534	\N	1A3D	C201	UES013	P	AMK2	WEDNESDAY	3	09:40:00	11:20:00	First Week
535	\N	1A3D	H222	UES013	P	MBK	WEDNESDAY	3	09:40:00	11:20:00	Second Week
851	\N	1A9B	B105	UES013	P	HDJ	THURSDAY	3	09:40:00	11:20:00	First Week
852	\N	1A9B	H221	UES013	P	SHT	THURSDAY	3	09:40:00	11:20:00	Second Week
854	\N	1A9C	H222	UES013	P	TA8	THURSDAY	3	09:40:00	11:20:00	Second Week
1948	\N	2C3E	F314	UTA016	P	AA	THURSDAY	3	09:40:00	11:20:00	Second Week
1523	\N	2X1A	F315	UTA016	P	RKS	THURSDAY	3	09:40:00	11:20:00	First Week
2414	\N	2Q3E	L202	UCS303	P	VAP	TUESDAY	3	09:40:00	11:20:00	\N
2419	\N	2Q3A	L011	UTA018	P	HAS	WEDNESDAY	3	09:40:00	11:20:00	\N
2420	\N	2Q3B	L208	UTA018	P	\N	WEDNESDAY	3	09:40:00	11:20:00	\N
2445	\N	2F1B	G249	UES012	P	\N	THURSDAY	3	09:40:00	11:20:00	\N
2446	\N	2F1C	G203	UMA035	P	TV	THURSDAY	3	09:40:00	11:20:00	\N
2455	\N	2F1A	B204	UTA016	P	\N	TUESDAY	3	09:40:00	11:20:00	First Week
2457	\N	2F1B	C212	UTA016	P	\N	TUESDAY	3	09:40:00	11:20:00	First Week
2459	\N	2F1C	C325	UEC612	P	BG	TUESDAY	3	09:40:00	11:20:00	\N
2498	\N	2F2A	F314	UTA016	P	\N	TUESDAY	3	09:40:00	11:20:00	Second Week
2500	\N	2F2B	F315	UTA016	P	\N	TUESDAY	3	09:40:00	11:20:00	Second Week
2522	\N	2F3A	G249	UES012	P	\N	MONDAY	3	09:40:00	11:20:00	\N
2523	\N	2F3B	B204	UTA016	P	\N	MONDAY	3	09:40:00	11:20:00	First Week
2525	\N	2F3C	C212	UTA016	P	\N	MONDAY	3	09:40:00	11:20:00	First Week
2546	\N	2F3A	B204	UTA016	P	\N	WEDNESDAY	3	09:40:00	11:20:00	First Week
2555	\N	2S1A	B211	UES301	P	\N	FRIDAY	3	09:40:00	11:20:00	\N
2556	\N	2S1E	H220	ULC301	P	ALK	FRIDAY	3	09:40:00	11:20:00	\N
2694	\N	2D1B	C217	UES302	P	TA7	WEDNESDAY	3	09:40:00	11:20:00	\N
2722	\N	2O1A	C334	UEC304	P	\N	THURSDAY	3	09:40:00	11:20:00	\N
2723	\N	2O1C	C332	UNC501	P	MJS	THURSDAY	3	09:40:00	11:20:00	\N
2724	\N	2O1D	C328	UNC401	P	AKA	THURSDAY	3	09:40:00	11:20:00	\N
2725	\N	2O1E	C327	UNC302	P	TSP	THURSDAY	3	09:40:00	11:20:00	\N
2735	\N	2O1A	C332	UNC501	P	\N	TUESDAY	3	09:40:00	11:20:00	\N
2736	\N	2O1B	C328	UNC401	P	SSK	TUESDAY	3	09:40:00	11:20:00	\N
2737	\N	2O1C	C334	UEC304	P	\N	TUESDAY	3	09:40:00	11:20:00	\N
2738	\N	2O1D	C327	UEC302	P	ANS	TUESDAY	3	09:40:00	11:20:00	\N
2766	\N	2O2C	C328	UNC401	P	DKR	MONDAY	3	09:40:00	11:20:00	\N
2767	\N	2O2D	C332	UNC501	P	SUK	MONDAY	3	09:40:00	11:20:00	\N
2796	\N	2O2A	B305	UCS321	P	SMV	WEDNESDAY	3	09:40:00	11:20:00	\N
2803	\N	2O3D	C327	UNC302	P	ANS	FRIDAY	3	09:40:00	11:20:00	\N
2855	\N	2V1A	F314	UTA016	P	\N	MONDAY	3	09:40:00	11:20:00	Second Week
2857	\N	2V1B	F315	UTA016	P	\N	MONDAY	3	09:40:00	11:20:00	Second Week
2858	\N	2V1C	C325	UEC612	P	\N	MONDAY	3	09:40:00	11:20:00	\N
2888	\N	2V1B	C325	UEC612	P	MB	WEDNESDAY	3	09:40:00	11:20:00	\N
2890	\N	2V1C	F314	UTA016	P	\N	WEDNESDAY	3	09:40:00	11:20:00	Second Week
3065	\N	2H2A	H108	UME309	P	SSM	WEDNESDAY	3	09:40:00	11:20:00	\N
3066	\N	2H2C	H108	UME309	P	KRC	WEDNESDAY	3	09:40:00	11:20:00	\N
3099	\N	3X1D	L103	UAI504	P	\N	THURSDAY	3	09:40:00	11:20:00	\N
3100	\N	3X1E	L312	UAI502	P	SJ	THURSDAY	3	09:40:00	11:20:00	\N
3115	\N	3X1B	L103	UAI504	P	\N	WEDNESDAY	3	09:40:00	11:20:00	\N
3116	\N	3X1C	L312	UAI502	P	SJ	WEDNESDAY	3	09:40:00	11:20:00	\N
3117	\N	3X1D	L430	UAI501	P	\N	WEDNESDAY	3	09:40:00	11:20:00	\N
3334	\N	3C1A	L409	UCS615	P	ALK-RA	FRIDAY	3	09:40:00	11:20:00	\N
3335	\N	3C1B	L408	UCS615	P	ABK	FRIDAY	3	09:40:00	11:20:00	\N
3336	\N	3C1D	L402	UCS553	P	\N	FRIDAY	3	09:40:00	11:20:00	\N
3337	\N	3C1H	L401	UCS553	P	KAK-RA	FRIDAY	3	09:40:00	11:20:00	\N
3363	\N	3C1F	L103	UCS553	P	SHM-RA	TUESDAY	3	09:40:00	11:20:00	\N
3398	\N	3C2B	L313	UML501	P	MCL	MONDAY	3	09:40:00	11:20:00	\N
3399	\N	3C2C	L105	UCS503	P	JHS-RA	MONDAY	3	09:40:00	11:20:00	\N
3400	\N	3C2E	L102	UCS553	P	CHN	MONDAY	3	09:40:00	11:20:00	\N
3416	\N	3C2D	L401	UCS553	P	DEG-RA	TUESDAY	3	09:40:00	11:20:00	\N
3417	\N	3C2E	L501	UCS503	P	VJY	TUESDAY	3	09:40:00	11:20:00	\N
3479	\N	3C4B	L105	UCS503	P	DAM-RA	FRIDAY	3	09:40:00	11:20:00	\N
3480	\N	3C4E	L308	UML501	P	\N	FRIDAY	3	09:40:00	11:20:00	\N
3484	\N	3C4A	L408	UCS615	P	MNV-RA	MONDAY	3	09:40:00	11:20:00	\N
3485	\N	3C4B	L409	UCS615	P	KML-RA	MONDAY	3	09:40:00	11:20:00	\N
3486	\N	3C4C	L103	UCS553	P	CHC-RA	MONDAY	3	09:40:00	11:20:00	\N
3487	\N	3C4D	L009	UML501	P	SHK-RA	MONDAY	3	09:40:00	11:20:00	\N
3488	\N	3C4E	L104	UCS503	P	KRT-TA	MONDAY	3	09:40:00	11:20:00	\N
3786	\N	3Q3E	L105	UCS503	P	KML	THURSDAY	3	09:40:00	11:20:00	\N
3793	\N	3Q3E	L301	UCS420	P	MMK	TUESDAY	3	09:40:00	11:20:00	\N
3810	\N	3Q4A	L301	UCS420	P	MMK	MONDAY	3	09:40:00	11:20:00	\N
3849	\N	3P1A	L501	UCS503	P	JHS-RA	WEDNESDAY	3	09:40:00	11:20:00	\N
3854	\N	3F1A	C221	UEC750	P	RJS	FRIDAY	3	09:40:00	11:20:00	\N
3855	\N	3F1C	B214	UEC519	P	HSS	FRIDAY	3	09:40:00	11:20:00	\N
3856	\N	3F1D	C210	UEC512	P	HS	FRIDAY	3	09:40:00	11:20:00	\N
4026	\N	3S1B	C113	UEE512	P	TA1	MONDAY	3	09:40:00	11:20:00	\N
4027	\N	3S1C	D206B	ULC502	P	ADG	MONDAY	3	09:40:00	11:20:00	\N
4028	\N	3S1D	C323	ULC501	P	TA9	MONDAY	3	09:40:00	11:20:00	\N
4029	\N	3S1E	H220	ULC502	P	TA6	MONDAY	3	09:40:00	11:20:00	\N
4043	\N	3S1B	D206B	ULC502	P	ADG	THURSDAY	3	09:40:00	11:20:00	\N
4044	\N	3S1C	C217	UEE508	P	TA13	THURSDAY	3	09:40:00	11:20:00	\N
4045	\N	3S1D	H223	ULC601	P	SBH	THURSDAY	3	09:40:00	11:20:00	\N
4046	\N	3S1E	C113	UEE512	P	MKS	THURSDAY	3	09:40:00	11:20:00	\N
4079	\N	3E1A	C225	UEIXXX	P	NJS	MONDAY	3	09:40:00	11:20:00	\N
4080	\N	3E1B	B213	UEI608	P	RA	MONDAY	3	09:40:00	11:20:00	\N
2526	\N	2F3C	F315	UTA016	P	GTS	MONDAY	3	09:40:00	11:20:00	Second Week
2856	\N	2V1B	F315	UTA016	P	GTS	MONDAY	3	09:40:00	11:20:00	First Week
2456	\N	2F1A	F314	UTA016	P	PKC	TUESDAY	3	09:40:00	11:20:00	Second Week
2458	\N	2F1B	F315	UTA016	P	VJ	TUESDAY	3	09:40:00	11:20:00	Second Week
2499	\N	2F2B	F315	UTA016	P	VJ	TUESDAY	3	09:40:00	11:20:00	First Week
2547	\N	2F3A	F314	UTA016	P	ASO	WEDNESDAY	3	09:40:00	11:20:00	Second Week
2889	\N	2V1C	F314	UTA016	P	ASO	WEDNESDAY	3	09:40:00	11:20:00	First Week
4088	\N	3E1A	C223	UEIXXX	P	AMT	THURSDAY	3	09:40:00	11:20:00	\N
4102	\N	3E1A	C220	UEI604	P	TA5	WEDNESDAY	3	09:40:00	11:20:00	\N
4103	\N	3E1B	D207	UEI601	P	GK	WEDNESDAY	3	09:40:00	11:20:00	\N
4108	\N	3D1A	C102	UEE510	P	PBK	FRIDAY	3	09:40:00	11:20:00	\N
4109	\N	3D1B	C113	UEE504	P	MBK	FRIDAY	3	09:40:00	11:20:00	\N
4110	\N	3D1C	D206B	ULC601	P	TA4	FRIDAY	3	09:40:00	11:20:00	\N
4206	\N	3O2D	C326	UEC502	P	\N	FRIDAY	3	09:40:00	11:20:00	\N
4210	\N	3O2A	C203	UEC502	P	\N	MONDAY	3	09:40:00	11:20:00	\N
4211	\N	3O2B	C333	UNC503	P	DVG	MONDAY	3	09:40:00	11:20:00	\N
4304	\N	3V1C	C203	UEC502	P	\N	FRIDAY	3	09:40:00	11:20:00	\N
4432	\N	3W1D	H107	UML501	P	STG	WEDNESDAY	3	09:40:00	11:20:00	\N
4498	\N	3H2C	L101	UTA024	P	AMK	MONDAY	3	09:40:00	11:20:00	Second Week
4733	\N	4C3I	L106	UCS802	P	ARS-RA	WEDNESDAY	3	09:40:00	11:20:00	\N
4734	\N	4C3Z	L107	UCS802	P	\N	WEDNESDAY	3	09:40:00	11:20:00	\N
4737	\N	4C4B	L107	UCS802	P	RSD-RA	FRIDAY	3	09:40:00	11:20:00	\N
4917	\N	4D1B	H220	UMA601	P	DM	THURSDAY	3	09:40:00	11:20:00	\N
4975	\N	4O2B	C210	UEC640	P	HVR	WEDNESDAY	3	09:40:00	11:20:00	\N
4993	\N	4V1C	B214	UEC519	P	HSS	WEDNESDAY	3	09:40:00	11:20:00	\N
3236	\N	3A1B	B124	UCH401	P	CS	TUESDAY	4	10:30:00	12:10:00	\N
3244	\N	3A1A	C120	UCH501	P	SC	WEDNESDAY	4	10:30:00	12:10:00	\N
4860	\N	4F2B	B203	UEC720	P	RAK	WEDNESDAY	4	10:30:00	12:10:00	\N
58	\N	1X2A	H221	UES013	P	\N	MONDAY	5	11:20:00	13:00:00	First Week
61	\N	1X2B	H222	UES013	P	\N	MONDAY	5	11:20:00	13:00:00	Second Week
73	\N	1X2D	G253A	UCB009	P	TA19	THURSDAY	5	11:20:00	13:00:00	\N
318	\N	1D1A	D119	UES101	P	\N	WEDNESDAY	5	11:20:00	13:00:00	Second Week
338	\N	1A1A	G114	UCB009	P	MRP	MONDAY	5	11:20:00	13:00:00	\N
339	\N	1A1B	G141	UCB009	P	KPU	MONDAY	5	11:20:00	13:00:00	\N
340	\N	1A1C	G253A	UCB009	P	SBA	MONDAY	5	11:20:00	13:00:00	\N
749	\N	1A7A	L007	UES103	P	PCH	THURSDAY	5	11:20:00	13:00:00	\N
750	\N	1A7B	L008	UES103	P	KVT-RA	THURSDAY	5	11:20:00	13:00:00	\N
751	\N	1A7C	B105	UES013	P	\N	THURSDAY	5	11:20:00	13:00:00	First Week
837	\N	1A9E	C201	UES013	P	\N	FRIDAY	5	11:20:00	13:00:00	First Week
838	\N	1A9E	C201	UES013	P	\N	FRIDAY	5	11:20:00	13:00:00	Second Week
914	\N	1B1G	C309	UHU003	P	\N	MONDAY	5	11:20:00	13:00:00	\N
915	\N	1B1H	B223	UHU003	P	SPK	MONDAY	5	11:20:00	13:00:00	\N
1040	\N	1B2G	G312	UPH013	P	RKR	WEDNESDAY	5	11:20:00	13:00:00	\N
1041	\N	1B2H	G310	UPH013	P	\N	WEDNESDAY	5	11:20:00	13:00:00	\N
1079	\N	1B3H	CED CAD	UES101	P	\N	MONDAY	5	11:20:00	13:00:00	\N
1099	\N	1B3E	G310	UPH013	P	MJS	THURSDAY	5	11:20:00	13:00:00	\N
1111	\N	1B3C	CED CAD	UES101	P	SBJ	TUESDAY	5	11:20:00	13:00:00	\N
1112	\N	1B3G	G325	UPH013	P	\N	TUESDAY	5	11:20:00	13:00:00	\N
1609	\N	2J1A	H222	UBM031	P	TA14	THURSDAY	5	11:20:00	13:00:00	\N
1893	\N	2C2E	F206	UTA016	P	\N	THURSDAY	5	11:20:00	13:00:00	First Week
1894	\N	2C2E	F206	UTA016	P	\N	THURSDAY	5	11:20:00	13:00:00	Second Week
2057	\N	2C5A	L208	UTA018	P	\N	THURSDAY	5	11:20:00	13:00:00	\N
2058	\N	2C5E	G201	UMA021	P	TA29	THURSDAY	5	11:20:00	13:00:00	\N
2225	\N	2 UNSW	L501	UTA018	P	\N	THURSDAY	5	11:20:00	13:00:00	\N
2822	\N	2O3D	C334	UEC304	P	AKC	THURSDAY	5	11:20:00	13:00:00	\N
3316	\N	3R1B	E312	UHU042	P	NSD	THURSDAY	5	11:20:00	13:00:00	\N
3317	\N	3R1C	L010	UCT501	P	RAJ	THURSDAY	5	11:20:00	13:00:00	\N
3324	\N	3R1A	E306	UHU042	P	NSD	TUESDAY	5	11:20:00	13:00:00	\N
3325	\N	3R1B	L201	UCT502	P	SUG	TUESDAY	5	11:20:00	13:00:00	\N
3343	\N	3C1A	L104	UCS503	P	PRM-RA	MONDAY	5	11:20:00	13:00:00	\N
3344	\N	3C1B	L105	UCS503	P	ASB	MONDAY	5	11:20:00	13:00:00	\N
3345	\N	3C1G	L408	UCS615	P	ABK	MONDAY	5	11:20:00	13:00:00	\N
3346	\N	3C1H	L409	UCS615	P	NIS	MONDAY	5	11:20:00	13:00:00	\N
3392	\N	3C2A	L402	UCS553	P	DIM-RA	FRIDAY	5	11:20:00	13:00:00	\N
3393	\N	3C2D	L408	UCS615	P	PRK-RA	FRIDAY	5	11:20:00	13:00:00	\N
3394	\N	3C2E	L409	UCS615	P	ANP	FRIDAY	5	11:20:00	13:00:00	\N
3909	\N	3F1D	C221	UEC750	P	\N	WEDNESDAY	5	11:20:00	13:00:00	\N
3921	\N	3F2A	B214	UEC519	P	AKS	FRIDAY	5	11:20:00	13:00:00	\N
3922	\N	3F2C	C210	UEC512	P	KBS	FRIDAY	5	11:20:00	13:00:00	\N
3927	\N	3F2A	C202	UEC513	P	HVR	MONDAY	5	11:20:00	13:00:00	\N
4034	\N	3S1E	C323	ULC501	P	RVK	MONDAY	5	11:20:00	13:00:00	\N
4776	\N	4Q1B	F316	UHU005	P	\N	THURSDAY	5	11:20:00	13:00:00	\N
4777	\N	4Q1C	L401	UCS802	P	GUS-RA	THURSDAY	5	11:20:00	13:00:00	\N
4778	\N	4Q1D	L402	UCS802	P	NS	THURSDAY	5	11:20:00	13:00:00	\N
4779	\N	4Q1E	L106	UCS802	P	SHB	THURSDAY	5	11:20:00	13:00:00	\N
4780	\N	4Q1F	L107	UCS802	P	\N	THURSDAY	5	11:20:00	13:00:00	\N
4802	\N	4Q2C	L106	UCS802	P	NKA	FRIDAY	5	11:20:00	13:00:00	\N
4803	\N	4Q2D	L107	UCS802	P	RFG-RA	FRIDAY	5	11:20:00	13:00:00	\N
4809	\N	4Q2F	L429	UCS802	P	RUB	THURSDAY	5	11:20:00	13:00:00	\N
4869	\N	4S1C	C113	ULC603	P	TA8	THURSDAY	5	11:20:00	13:00:00	\N
119	\N	1J1A	G325	UPH010	P	\N	TUESDAY	8	13:50:00	15:30:00	\N
126	\N	1J1A	G253A	UCB028	P	\N	WEDNESDAY	8	13:50:00	15:30:00	Second Week
60	\N	1X2B	H222	UES013	P	TA2	MONDAY	5	11:20:00	13:00:00	First Week
752	\N	1A7C	H221	UES013	P	TA7	THURSDAY	5	11:20:00	13:00:00	Second Week
836	\N	1A9D	H221	UES013	P	SVG	FRIDAY	5	11:20:00	13:00:00	Second Week
317	\N	1D1A	CED CAD(CD119)	UES101	P	MNK	WEDNESDAY	5	11:20:00	13:00:00	First Week
125	\N	1J1A	CBTL(G253-A)	UCB028	P	TA2	WEDNESDAY	8	13:50:00	15:30:00	First Week
2033	\N	2C5E	F315	UTA016	P	DG	FRIDAY	5	11:20:00	13:00:00	Second Week
4497	\N	3H2C	L101	UTA024	P	SAS-RA	MONDAY	3	09:40:00	11:20:00	First Week
172	\N	1G1C	D119	UES101	P	\N	WEDNESDAY	8	13:50:00	15:30:00	\N
341	\N	1A1D	G114	UCB009	P	PV	MONDAY	8	13:50:00	15:30:00	\N
342	\N	1A1E	G141	UCB009	P	TA5	MONDAY	8	13:50:00	15:30:00	\N
343	\N	1A1F	G253A	UCB009	P	TA14	MONDAY	8	13:50:00	15:30:00	\N
344	\N	1A1G	L007	UES103	P	KNK-RA	MONDAY	8	13:50:00	15:30:00	\N
345	\N	1A1H	L008	UES103	P	RCH-RA	MONDAY	8	13:50:00	15:30:00	\N
2037	\N	2C5C	L201	UCS303	P	MDP-RA	FRIDAY	8	13:50:00	15:30:00	\N
2038	\N	2C5D	G201	UMA021	P	PRO	FRIDAY	8	13:50:00	15:30:00	\N
2039	\N	2C5E	L004	UCS301	P	PKV-RA	FRIDAY	8	13:50:00	15:30:00	\N
2048	\N	2C5A	L004	UCS301	P	TBH	MONDAY	8	13:50:00	15:30:00	\N
2049	\N	2C5B	L005	UCS301	P	SNH-RA	MONDAY	8	13:50:00	15:30:00	\N
2050	\N	2C5D	L201	UCS303	P	MDY-RA	MONDAY	8	13:50:00	15:30:00	\N
2060	\N	2C5C	C212	UTA016	P	DG	THURSDAY	8	13:50:00	15:30:00	Second Week
2061	\N	2C5D	L209	UTA018	P	MDY-RA	THURSDAY	8	13:50:00	15:30:00	\N
2610	\N	2E1C	B211	UEI301	P	SGK	FRIDAY	8	13:50:00	15:30:00	\N
2615	\N	2E1A	B301	UCS321	P	\N	MONDAY	8	13:50:00	15:30:00	\N
2628	\N	2E1B	B211	UEE301	P	SGK	THURSDAY	8	13:50:00	15:30:00	\N
3260	\N	3B1A	E204	UCE521	P	\N	MONDAY	8	13:50:00	15:30:00	\N
3411	\N	3C2D	L501	UCS503	P	SOR	THURSDAY	8	13:50:00	15:30:00	\N
3412	\N	3C2E	L009	UML501	P	KAG-RA	THURSDAY	8	13:50:00	15:30:00	\N
3434	\N	3C3A	L408	UCS615	P	\N	FRIDAY	8	13:50:00	15:30:00	\N
3861	\N	3F1C	C221	UEC750	P	SV	FRIDAY	8	13:50:00	15:30:00	\N
3948	\N	3F2C	C221	UEC750	P	RJS	TUESDAY	8	13:50:00	15:30:00	\N
4271	\N	3O3B	C333	UNC503	P	\N	MONDAY	8	13:50:00	15:30:00	\N
4294	\N	3O3B	C328	UEC716	P	AUS	WEDNESDAY	8	13:50:00	15:30:00	\N
4536	\N	3H2B	H106	UME718	P	SKM	WEDNESDAY	8	13:50:00	15:30:00	\N
4541	\N	4J1A	C223	UBM706	P	RCH	FRIDAY	8	13:50:00	15:30:00	\N
4548	\N	4J1A	C323	UBM701	P	JS	TUESDAY	8	13:50:00	15:30:00	\N
4652	\N	4C1F	F304	UHU005	P	\N	WEDNESDAY	8	13:50:00	15:30:00	\N
4821	\N	4Q2G	L429	UCS802	P	RUB	TUESDAY	8	13:50:00	15:30:00	\N
4890	\N	4E1A	C220	UEI801	P	SWT	MONDAY	8	13:50:00	15:30:00	\N
4913	\N	4D1A	C113	ULC603	P	SKA	MONDAY	8	13:50:00	15:30:00	\N
4914	\N	4D1D	H223	UMA601	P	TA6	MONDAY	8	13:50:00	15:30:00	\N
4919	\N	4D1A	H220	UMA601	P	DM	THURSDAY	8	13:50:00	15:30:00	\N
4952	\N	4O1D	C210	UEC640	P	KSS	TUESDAY	8	13:50:00	15:30:00	\N
4953	\N	4O1E	C202	UEC735	P	DVG	TUESDAY	8	13:50:00	15:30:00	\N
4964	\N	4O2D	C210	UEC640	P	KSS	FRIDAY	8	13:50:00	15:30:00	\N
4965	\N	4O2E	C210	UEC640	P	KSS	FRIDAY	8	13:50:00	15:30:00	\N
4969	\N	4O2A	C328	UEC642	P	AJK	THURSDAY	8	13:50:00	15:30:00	\N
4970	\N	4O2B	C328	UEC642	P	AJK	THURSDAY	8	13:50:00	15:30:00	\N
4972	\N	4O2C	C328	UEC642	P	AJK	TUESDAY	8	13:50:00	15:30:00	\N
4973	\N	4O2D	C333	UEC642	P	SS	TUESDAY	8	13:50:00	15:30:00	\N
4974	\N	4O2E	C328	UEC642	P	AJK	TUESDAY	8	13:50:00	15:30:00	\N
4976	\N	4O2C	C210	UEC640	P	KSS	WEDNESDAY	8	13:50:00	15:30:00	\N
4979	\N	4V1A	C211	UEC634	P	AJK	FRIDAY	8	13:50:00	15:30:00	\N
4987	\N	4V1B	B214	UEC519	P	AKS	THURSDAY	8	13:50:00	15:30:00	\N
4991	\N	4V1A	B214	UEC519	P	HSS	TUESDAY	8	13:50:00	15:30:00	\N
4992	\N	4V1C	C334	UVD701	P	RS	TUESDAY	8	13:50:00	15:30:00	\N
4994	\N	4V1B	C221	UVD701	P	RS	WEDNESDAY	8	13:50:00	15:30:00	\N
1642	\N	2G1D	BIOPROCESS	UBT311	P	DS	THURSDAY	9	14:40:00	16:20:00	\N
1668	\N	2U1A	F104	UCS321	P	\N	THURSDAY	9	14:40:00	16:20:00	\N
1687	\N	2A1A	H108	UCH302	P	NS	FRIDAY	9	14:40:00	16:20:00	\N
1693	\N	2A1A	B118	UCH307	P	HPB	MONDAY	9	14:40:00	16:20:00	\N
1694	\N	2A1B	B112	UCH409	P	VP	MONDAY	9	14:40:00	16:20:00	\N
1717	\N	2A1A	B112	UCH409	P	VP	WEDNESDAY	9	14:40:00	16:20:00	\N
1718	\N	2A1B	B118	UCH307	P	HPB	WEDNESDAY	9	14:40:00	16:20:00	\N
143	\N	1G1B	D119	UES101	P	\N	MONDAY	10	15:30:00	17:10:00	Second Week
918	\N	1B1B	D102	UES101	P	AMT	MONDAY	10	15:30:00	17:10:00	\N
925	\N	1B1A	G312	UPH013	P	\N	THURSDAY	10	15:30:00	17:10:00	\N
926	\N	1B1B	G310	UPH013	P	DPS	THURSDAY	10	15:30:00	17:10:00	\N
927	\N	1B1C	G325	UPH013	P	SOJ	THURSDAY	10	15:30:00	17:10:00	\N
1186	\N	1B4A	G312	UPH013	P	ALU	TUESDAY	10	15:30:00	17:10:00	\N
1187	\N	1B4B	G310	UPH013	P	SAK	TUESDAY	10	15:30:00	17:10:00	\N
1188	\N	1B4C	G325	UPH013	P	DKS	TUESDAY	10	15:30:00	17:10:00	\N
1396	\N	1B8E	B223	UHU003	P	\N	MONDAY	10	15:30:00	17:10:00	\N
1592	\N	2X2C	F315	UTA016	P	\N	WEDNESDAY	10	15:30:00	17:10:00	Second Week
1793	\N	2R1A	L103	UCT203	P	RIR	WEDNESDAY	10	15:30:00	17:10:00	\N
1809	\N	2C1B	L201	UCS303	P	SHD	FRIDAY	10	15:30:00	17:10:00	\N
1811	\N	2C1G	L004	UCS301	P	VSH	FRIDAY	10	15:30:00	17:10:00	\N
1812	\N	2C1H	L005	UCS301	P	SHU-RA	FRIDAY	10	15:30:00	17:10:00	\N
2206	\N	2C8B	F314	UTA016	P	\N	FRIDAY	10	15:30:00	17:10:00	Second Week
2213	\N	2 TCD	L003	UCS301	P	ANK-RA	MONDAY	10	15:30:00	17:10:00	\N
2214	\N	2 UOQ	L003	UCS301	P	ANK-RA	MONDAY	10	15:30:00	17:10:00	\N
1591	\N	2X2C	F315	UTA016	P	VKH	WEDNESDAY	10	15:30:00	17:10:00	First Week
2205	\N	2C8B	F314	UTA016	P	SPS	FRIDAY	10	15:30:00	17:10:00	First Week
1593	\N	2X2D	G204	UMA021	P	TA33	WEDNESDAY	10	15:30:00	17:10:00	Second Week
2059	\N	2C5C	F315	UTA016	P	DG	THURSDAY	8	13:50:00	15:30:00	Second Week
2203	\N	2 UOQ	ACTIVITY SPACE 2	UTA036	P	SK	FRIDAY	10	15:30:00	17:10:00	First Week
2204	\N	2 UOQ	ACTIVITY SPACE 2	UTA036	P	SPP	FRIDAY	10	15:30:00	17:10:00	Second Week
2201	\N	2 UNSW	ACTIVITY SPACE 2	UTA036	P	SK	FRIDAY	10	15:30:00	17:10:00	First Week
2202	\N	2 UNSW	ACTIVITY SPACE 2	UTA036	P	SPP	FRIDAY	10	15:30:00	17:10:00	Second Week
2200	\N	2 TCD	ACTIVITY SPACE 2	UTA036	P	SPP	FRIDAY	10	15:30:00	17:10:00	Second Week
2600	\N	2S1B	H223	ULC301	P	TA12	WEDNESDAY	10	15:30:00	17:10:00	\N
2619	\N	2E1C	B211	UEI408	P	TA2	MONDAY	10	15:30:00	17:10:00	\N
2620	\N	2E1D	D206B	UES034	P	TA5	MONDAY	10	15:30:00	17:10:00	\N
2721	\N	2O1A	B304	UCS321	P	SMV	MONDAY	10	15:30:00	17:10:00	\N
2730	\N	2O1A	C327	UNC302	P	ANS	THURSDAY	10	15:30:00	17:10:00	\N
2731	\N	2O1B	C334	UEC304	P	MKR	THURSDAY	10	15:30:00	17:10:00	\N
2732	\N	2O1C	C328	UNC401	P	AKA	THURSDAY	10	15:30:00	17:10:00	\N
2793	\N	2O2A	C327	UNC302	P	CDM	TUESDAY	10	15:30:00	17:10:00	\N
2794	\N	2O2E	C334	UEC304	P	ARP	TUESDAY	10	15:30:00	17:10:00	\N
2809	\N	2O3B	C332	UNC501	P	ISN-RA	FRIDAY	10	15:30:00	17:10:00	\N
2810	\N	2O3C	C327	UNC302	P	TSP	FRIDAY	10	15:30:00	17:10:00	\N
3077	\N	2W1C	CAM	URA302	P	MAA	WEDNESDAY	10	15:30:00	17:10:00	\N
3078	\N	2W1D	CAD-1	UMT404	P	RKR	WEDNESDAY	10	15:30:00	17:10:00	\N
3167	\N	3G1A	F208	UBT521	P	\N	THURSDAY	10	15:30:00	17:10:00	\N
3214	\N	3U1A	D122	UCC501	P	\N	WEDNESDAY	10	15:30:00	17:10:00	\N
3231	\N	3A1A	BC124	UCH401	P	AC	THURSDAY	10	15:30:00	17:10:00	\N
3232	\N	3A1B	C120	UCH501	P	SKA	THURSDAY	10	15:30:00	17:10:00	\N
3240	\N	3A1A	E310	UCH509	P	\N	TUESDAY	10	15:30:00	17:10:00	\N
4037	\N	3S1B	C217	UEE508	P	TA13	MONDAY	10	15:30:00	17:10:00	\N
4038	\N	3S1C	C113	UEE512	P	MKS	MONDAY	10	15:30:00	17:10:00	\N
4446	\N	3H1C	B216	UTA024	P	SAS-R	FRIDAY	10	15:30:00	17:10:00	Second Week
4453	\N	3H1A	F107	UME633	P	\N	MONDAY	10	15:30:00	17:10:00	\N
4564	\N	4G1A	B213	UBT832	P	\N	TUESDAY	10	15:30:00	17:10:00	\N
4637	\N	4C1D	F304	UHU005	P	\N	THURSDAY	10	15:30:00	17:10:00	\N
4638	\N	4C1I	L107	UCS802	P	AA	THURSDAY	10	15:30:00	17:10:00	\N
4639	\N	4C1Z	L106	UCS802	P	GUS-RA	THURSDAY	10	15:30:00	17:10:00	\N
4644	\N	4C1B	F304	UHU005	P	\N	TUESDAY	10	15:30:00	17:10:00	\N
4645	\N	4C1H	L429	UCS802	P	AAS	TUESDAY	10	15:30:00	17:10:00	\N
4654	\N	4C1C	F304	UHU005	P	\N	WEDNESDAY	10	15:30:00	17:10:00	\N
4856	\N	4F2D	C211	UEC719	P	RSK	THURSDAY	10	15:30:00	17:10:00	\N
5086	\N	1A2G	E304	UMA022	T	H221	MONDAY	2	08:50:00	09:40:00	First Week
5087	\N	1A2G	E304	UMA022	T	B105	MONDAY	2	08:50:00	09:40:00	Second Week
5088	\N	1A2H	E305	UES013	T	H222	MONDAY	2	08:50:00	09:40:00	First Week
5089	\N	1A2H	E305	UES013	T	C201	MONDAY	2	08:50:00	09:40:00	Second Week
5090	\N	1A2H	C201	UES013	P	APC3	MONDAY	3	09:40:00	11:20:00	Second Week
486	\N	1A3A	B105	UES013	P	AAR	MONDAY	3	09:40:00	11:20:00	First Week
5091	\N	1A3B	C201	UES013	P	APC3	MONDAY	3	09:40:00	11:20:00	First Week
5092	\N	1A7A	H221	UES013	P	NF2	MONDAY	5	11:20:00	13:00:00	Second Week
5093	\N	1A7B	C201	UES013	P	APC9	MONDAY	5	11:20:00	13:00:00	First Week
5094	\N	1X2A	H221	UES013	P	NF-2	MONDAY	5	11:20:00	13:00:00	First Week
59	\N	1X2A	B105	UES013	P	HDJ	MONDAY	5	11:20:00	13:00:00	Second Week
5095	\N	1X2B	C201	UES013	P	APC9	MONDAY	5	11:20:00	13:00:00	Second Week
5096	\N	1A5C	B105	UES013	P	APC2	MONDAY	8	13:50:00	15:30:00	First Week
5097	\N	1A7E	C201	UES013	P	APC4	MONDAY	8	13:50:00	15:30:00	First Week
5098	\N	1A8A	B105	UES013	P	APC2	MONDAY	8	13:50:00	15:30:00	Second Week
5099	\N	1A8B	C201	UES013	P	APC4	MONDAY	8	13:50:00	15:30:00	Second Week
5100	\N	1X2C	H221	UES013	P	NF2	TUESDAY	1	08:00:00	09:40:00	First Week
5101	\N	1X2C	B105	UES013	P	APC2	TUESDAY	1	08:00:00	09:40:00	Second Week
5102	\N	1X2D	C201	UES013	P	APC4	TUESDAY	1	08:00:00	09:40:00	Second Week
5103	\N	1A1F	C201	UES013	P	APC9	TUESDAY	8	13:50:00	15:30:00	Second Week
5104	\N	1A4D	C201	UES013	P	APC9	TUESDAY	8	13:50:00	15:30:00	First Week
5105	\N	1A6E	C201	UES013	P	RF9	TUESDAY	10	15:30:00	17:10:00	Second Week
5106	\N	1A9A	H222	UES013	P	RF9	TUESDAY	10	15:30:00	17:10:00	Second Week
5107	\N	1A5D	H221	UES013	P	APC3	WEDNESDAY	1	08:00:00	09:40:00	Second Week
5108	\N	1A5E	H222	UES013	P	APC5	WEDNESDAY	1	08:00:00	09:40:00	Second Week
5109	\N	1C1A	B105	UES013	P	APC3	WEDNESDAY	1	08:00:00	09:40:00	Second Week
5110	\N	1C1B	C201	UES013	P	APC5	WEDNESDAY	1	08:00:00	09:40:00	Second Week
5111	1A4	\N	LP102	UCB009	L	B105	WEDNESDAY	4	10:30:00	11:20:00	First Week
5112	1A4	\N	LP102	UCB009	L	H221	WEDNESDAY	4	10:30:00	11:20:00	Second Week
5113	\N	1A1H	C201	UES013	P	APC6	WEDNESDAY	5	11:20:00	13:00:00	Second Week
5114	\N	1A4B	C201	UES013	P	APC6	WEDNESDAY	5	11:20:00	13:00:00	First Week
5115	\N	1A4E	E311	UES013	T	B105	WEDNESDAY	9	14:40:00	15:30:00	First Week
5116	\N	1A4E	E311	UES013	T	H221	WEDNESDAY	9	14:40:00	15:30:00	Second Week
5117	\N	1A1A	B105	UES013	P	APC3	WEDNESDAY	10	15:30:00	17:10:00	Second Week
5118	\N	1A1B	C201	UES013	P	APC5	WEDNESDAY	10	15:30:00	17:10:00	Second Week
5119	\N	1A4E	B105	UES013	P	APC3	WEDNESDAY	10	15:30:00	17:10:00	First Week
5120	\N	1A1C	B105	UES013	P	APC9	THURSDAY	1	08:00:00	09:40:00	Second Week
5121	\N	1A1D	C201	UES013	P	RF9	THURSDAY	1	08:00:00	09:40:00	Second Week
5122	\N	1A5A	B105	UES013	P	APC9	THURSDAY	1	08:00:00	09:40:00	First Week
5123	\N	1A5B	C201	UES013	P	RF9	THURSDAY	1	08:00:00	09:40:00	First Week
853	\N	1A9C	C201	UES013	P	PK	THURSDAY	3	09:40:00	11:20:00	First Week
5124	\N	1A6A	B105	UES013	P	APC4	THURSDAY	5	11:20:00	13:00:00	Second Week
5125	\N	1A7C	B105	UES013	P	APC4	THURSDAY	5	11:20:00	13:00:00	First Week
2631	\N	2E1A	B216	UTA030	P	AMK-1	THURSDAY	10	15:30:00	17:10:00	First Week
2632	\N	2E1A	L101	UTA030	P	AKV	THURSDAY	10	15:30:00	17:10:00	Second Week
4445	\N	3H1C	B216	UTA024	P	AMK1	FRIDAY	10	15:30:00	17:10:00	First Week
5126	\N	1A2A	B105	UES013	P	APC2	THURSDAY	10	15:30:00	17:10:00	Second Week
5127	\N	1A3G	B105	UES013	P	APC2	THURSDAY	10	15:30:00	17:10:00	First Week
664	\N	1A6B	H222	UES013	P	TA14	FRIDAY	1	08:00:00	09:40:00	First Week
5128	\N	1A6B	C201	UES013	P	APC9	FRIDAY	1	08:00:00	09:40:00	Second Week
5129	\N	1A7D	C201	UES013	P	APC9	FRIDAY	1	08:00:00	09:40:00	First Week
5130	\N	1C1E	E304	UES013	T	H221	FRIDAY	2	08:50:00	09:40:00	First Week
5131	\N	1C1E	E304	UES013	T	B105	FRIDAY	2	08:50:00	09:40:00	Second Week
5132	\N	1A9E	E305	UMA022	T	C201	FRIDAY	4	10:30:00	11:20:00	First Week
5133	\N	1A9E	E305	UMA022	T	H222	FRIDAY	4	10:30:00	11:20:00	Second Week
5134	\N	1A9D	B105	UES013	P	APC6	FRIDAY	5	11:20:00	13:00:00	First Week
5135	\N	1A9E	C201	UES013	P	APC5	FRIDAY	5	11:20:00	13:00:00	First Week
5136	\N	1A9E	H222	UES013	P	?	FRIDAY	5	11:20:00	13:00:00	Second Week
5137	\N	1C1C	B105	UES013	P	APC6	FRIDAY	5	11:20:00	13:00:00	Second Week
5138	\N	1C1D	C201	UES013	P	APC5	FRIDAY	5	11:20:00	13:00:00	Second Week
5139	1B1	\N	LT103	UPH013	L	W	MONDAY	4	10:30:00	11:20:00	First Week
5140	1B1	\N	LT103	UPH013	L	SHOP	MONDAY	4	10:30:00	11:20:00	Second Week
5141	1G1	\N	T105	UES101	L	T105	MONDAY	7	13:00:00	13:50:00	First Week
5142	1G1	\N	T105	UES101	L	LP101	MONDAY	7	13:00:00	13:50:00	Second Week
5143	1G1	\N	LP101	UMA005	L	T105	MONDAY	8	13:50:00	14:40:00	Second Week
5144	\N	1D1B	CED CAD(CD119)	UES101	P	APC12	MONDAY	8	13:50:00	15:30:00	Second Week
5145	\N	1G1B	CED CAD(CD119)	UES101	P	APC10	MONDAY	10	15:30:00	17:10:00	Second Week
5146	\N	1B2A	G312	UPH013	P	LC28	TUESDAY	1	08:00:00	09:40:00	First Week
5147	\N	1B2A	G312	UPH013	P	LC41	TUESDAY	1	08:00:00	09:40:00	Second Week
5148	\N	1B1F	T302	UPH013	T	W	TUESDAY	2	08:50:00	09:40:00	First Week
5149	\N	1B1F	T302	UPH013	T	SHOP	TUESDAY	2	08:50:00	09:40:00	Second Week
5150	1B2	\N	LC41	LAB-1	L	\N	TUESDAY	2	08:50:00	09:40:00	Second Week
5151	\N	1B6C	CAD(D102)	UES101	P	\N	TUESDAY	3	09:40:00	11:20:00	Second Week
5152	\N	1B8A	CED CAD(CD 119)	UES101	P	APC-4	TUESDAY	3	09:40:00	11:20:00	Second Week
5153	1G1	\N	T105	UPH013	L	T105	TUESDAY	4	10:30:00	11:20:00	First Week
5154	1G1	\N	T105	UPH013	L	LP101	TUESDAY	4	10:30:00	11:20:00	Second Week
5155	1G1	\N	LP101	UMA005	L	T105	TUESDAY	5	11:20:00	12:10:00	Second Week
5156	\N	1B3A	CED CAD	UES101	P	APC-4	TUESDAY	10	15:30:00	17:10:00	Second Week
5157	1B3	\N	APC-4	LAB (C	L	LT101	TUESDAY	11	16:20:00	17:10:00	Second Week
5158	\N	1D1A	CED CAD(CD119)	UES101	P	APC9	WEDNESDAY	5	11:20:00	13:00:00	Second Week
5159	\N	1J1A	CBTL(G253-A)	UCB028	P	RF13	WEDNESDAY	8	13:50:00	15:30:00	Second Week
5160	\N	1B9A	CED CAD(CD 119)	UES101	P	APC-4	THURSDAY	3	09:40:00	11:20:00	Second Week
5161	1D1	\N	LP105	UES102	L	W	THURSDAY	4	10:30:00	11:20:00	First Week
5162	1D1	\N	LP105	UES102	L	SHOP	THURSDAY	4	10:30:00	11:20:00	Second Week
5163	\N	1B2D	G312	UPH013	P	LC24	FRIDAY	1	08:00:00	09:40:00	First Week
5164	\N	1B2D	G312	UPH013	P	LC25	FRIDAY	1	08:00:00	09:40:00	Second Week
5165	\N	1B2E	G310	UPH013	P	LC28	FRIDAY	1	08:00:00	09:40:00	First Week
5166	\N	1B2E	G310	UPH013	P	LC40	FRIDAY	1	08:00:00	09:40:00	Second Week
5167	1B2	\N	LC25	LAB-1	L	\N	FRIDAY	2	08:50:00	09:40:00	Second Week
5168	1B2	\N	LC40	LAB-2	L	\N	FRIDAY	2	08:50:00	09:40:00	Second Week
5169	1B8	\N	\N	VVK	L	\N	FRIDAY	2	08:50:00	09:40:00	\N
5170	1B8	\N	\N	APC-4	L	\N	FRIDAY	2	08:50:00	09:40:00	\N
5171	1G1	\N	T105	UHU003	L	T105	FRIDAY	2	08:50:00	09:40:00	First Week
5172	1G1	\N	T105	UHU003	L	LP101	FRIDAY	2	08:50:00	09:40:00	Second Week
5173	1G1	\N	LP101	UMA005	L	T105	FRIDAY	3	09:40:00	10:30:00	Second Week
5174	\N	1B3A	\N	MN	P	\N	FRIDAY	6	12:10:00	13:50:00	\N
5175	1B3	\N	\N	APC-4	L	\N	FRIDAY	6	12:10:00	13:00:00	\N
5176	2H1	\N	F102	BEST-E	L	F102	MONDAY	3	09:40:00	10:30:00	\N
5177	2H1	\N	F102	HP	L	F102	MONDAY	3	09:40:00	10:30:00	\N
5178	\N	2F3B	B204	UTA016	P	RF2	MONDAY	3	09:40:00	11:20:00	First Week
2524	\N	2F3B	F314	UTA016	P	APS	MONDAY	3	09:40:00	11:20:00	Second Week
5179	\N	2F3C	C212	UTA016	P	RF3	MONDAY	3	09:40:00	11:20:00	First Week
5180	\N	2V1A	B204	UTA016	P	RF2	MONDAY	3	09:40:00	11:20:00	Second Week
5181	\N	2V1B	C212	UTA016	P	RF3	MONDAY	3	09:40:00	11:20:00	Second Week
5182	2H1	\N	F102	BEST-S	L	F102	MONDAY	4	10:30:00	11:20:00	\N
5183	2H1	\N	F102	HP	L	F102	MONDAY	4	10:30:00	11:20:00	\N
5184	\N	2I1B	\N	BEST-E	P	SVG	MONDAY	4	10:30:00	12:10:00	First Week
5185	\N	2I1B	\N	BEST-E	P	RF3	MONDAY	4	10:30:00	12:10:00	Second Week
5187	\N	2I1A	BHL	BEST-S	P	RAW	MONDAY	5	11:20:00	13:00:00	Second Week
5186	\N	2I1A	BPL	BEST-S	P	JS	MONDAY	5	11:20:00	13:00:00	Week 3
5188	2H2	\N	F103	BEST-E	L	\N	MONDAY	6	12:10:00	13:00:00	\N
5189	\N	2H2A	F103	H	P	\N	MONDAY	6	12:10:00	13:50:00	\N
5190	\N	2S1A	E308	UMA301	T	B216	MONDAY	9	14:40:00	15:30:00	First Week
5191	\N	2S1A	E308	UMA301	T	L101	MONDAY	9	14:40:00	15:30:00	Second Week
5192	\N	2S1B	E302	ULC302	T	L101	MONDAY	9	14:40:00	15:30:00	First Week
5193	\N	2S1B	E302	ULC302	T	B216	MONDAY	9	14:40:00	15:30:00	Second Week
5194	\N	2F1A	B204	UTA016	P	RF1	TUESDAY	3	09:40:00	11:20:00	First Week
5195	\N	2F1B	C212	UTA016	P	RF10	TUESDAY	3	09:40:00	11:20:00	First Week
5196	\N	2F2A	B204	UTA016	P	RF1	TUESDAY	3	09:40:00	11:20:00	Second Week
5197	\N	2F2B	C212	UTA016	P	RF10	TUESDAY	3	09:40:00	11:20:00	Second Week
5198	\N	2I1C	\N	BEST-E	P	RF-2	TUESDAY	4	10:30:00	12:10:00	Second Week
5199	2I1	\N	F209	BEST3.	L	BSL	TUESDAY	4	10:30:00	11:20:00	First Week
5200	2I1	\N	F209	BEST3.	L	BHL	TUESDAY	4	10:30:00	11:20:00	Second Week
5201	2I1	\N	F209	BEST3.	L	BPL	TUESDAY	4	10:30:00	11:20:00	Week 3
5202	\N	2U1A	SM	UCC305	P	\N	TUESDAY	9	14:40:00	16:20:00	Second Week
5203	2U1	\N	\N	LAB (W	L	\N	TUESDAY	10	15:30:00	16:20:00	Second Week
5204	2V1	\N	\N	MKA	L	LT101	TUESDAY	11	16:20:00	17:10:00	First Week
5205	2V1	\N	\N	MKA	L	LT102	TUESDAY	11	16:20:00	17:10:00	Second Week
5206	\N	2E1B	B216	UTA030	P	PF3	WEDNESDAY	1	08:00:00	09:40:00	First Week
2647	\N	2E1B	L101	UTA030	P	SAS-RA	WEDNESDAY	1	08:00:00	09:40:00	Second Week
5207	\N	2D1B	B216	UTA030	P	PF3	WEDNESDAY	1	08:00:00	09:40:00	Second Week
5208	\N	2H1B	\N	BEST-E	P	RF-2	WEDNESDAY	1	08:00:00	09:40:00	Second Week
5210	\N	2H2B	BHL	BEST-S	P	SUK	WEDNESDAY	3	09:40:00	11:20:00	Second Week
5209	\N	2H2B	BPL	BEST-S	P	SNP	WEDNESDAY	3	09:40:00	11:20:00	Week 3
5211	2I1	\N	F103	BEST-E	L	F103	WEDNESDAY	3	09:40:00	10:30:00	\N
5212	2I1	\N	F103	HP L	L	F103	WEDNESDAY	3	09:40:00	10:30:00	\N
5213	\N	2F3A	B204	UTA016	P	RF2	WEDNESDAY	3	09:40:00	11:20:00	First Week
5214	\N	2V1C	B204	UTA016	P	RF2	WEDNESDAY	3	09:40:00	11:20:00	Second Week
5216	\N	2H2A	BHL	BEST-S	P	SUK	WEDNESDAY	5	11:20:00	13:00:00	Second Week
5215	\N	2H2A	BPL	BEST-S	P	SNP	WEDNESDAY	5	11:20:00	13:00:00	Week 3
5217	\N	2H1B	BHL	BEST-S	P	NF2	WEDNESDAY	8	13:50:00	15:30:00	Second Week
5218	\N	2E1C	E303	UMA032	T	B216	WEDNESDAY	9	14:40:00	15:30:00	First Week
5219	\N	2E1C	E303	UMA032	T	L101	WEDNESDAY	9	14:40:00	15:30:00	Second Week
5220	\N	2H1C	\N	BEST-E	P	RF-2	WEDNESDAY	9	14:40:00	16:20:00	Second Week
5222	2I1	\N	BHL	BEST-S	L	NF-2	WEDNESDAY	10	15:30:00	16:20:00	Second Week
5221	2I1	\N	BPL	BEST-S	L	JS	WEDNESDAY	10	15:30:00	16:20:00	Week 3
5223	2I1	\N	F103	BEST-E	L	F103	THURSDAY	2	08:50:00	09:40:00	\N
5224	2I1	\N	F103	HP L	L	F103	THURSDAY	2	08:50:00	09:40:00	\N
5226	\N	2H2C	BHL	BEST-S	P	SUK	THURSDAY	3	09:40:00	11:20:00	Second Week
5225	\N	2H2C	BPL	BEST-S	P	SNP	THURSDAY	3	09:40:00	11:20:00	Week 3
5227	\N	2H2B	CAD-2 LAB	BEST-E	P	MBD	THURSDAY	4	10:30:00	12:10:00	First Week
5228	\N	2H2B	CAD-2 LAB	BEST-E	P	RSJ	THURSDAY	4	10:30:00	12:10:00	Second Week
5229	\N	2I1A	\N	BEST-E	P	PN	THURSDAY	4	10:30:00	12:10:00	First Week
5230	\N	2I1A	\N	BEST-E	P	RF-2	THURSDAY	4	10:30:00	12:10:00	Second Week
5231	\N	2H1A	BHL	BEST-S	P	NF2	THURSDAY	8	13:50:00	15:30:00	Second Week
5232	\N	2V1D	B204	UTA016	P	RF1	THURSDAY	8	13:50:00	15:30:00	Second Week
5233	2H2	\N	\N	BEST E	L	PN	THURSDAY	10	15:30:00	16:20:00	First Week
5234	2H2	\N	\N	BEST E	L	RF-1	THURSDAY	10	15:30:00	16:20:00	Second Week
5235	\N	2H1B	CAD-1 LAB	BEST P	P	MBD	FRIDAY	1	08:00:00	09:40:00	First Week
5236	\N	2H1B	CAD-1 LAB	BEST P	P	RSJ	FRIDAY	1	08:00:00	09:40:00	Second Week
5237	\N	2I1D	\N	BEST-E	P	SVG	FRIDAY	1	08:00:00	09:40:00	First Week
5238	\N	2I1D	\N	BEST-E	P	RF-3	FRIDAY	1	08:00:00	09:40:00	Second Week
5239	\N	2H2A	\N	BEST-E	P	PN	FRIDAY	4	10:30:00	12:10:00	First Week
5240	\N	2H2A	\N	BEST-E	P	RF-1	FRIDAY	4	10:30:00	12:10:00	Second Week
5241	\N	2U1A	H108	UCC306	P	TPK	FRIDAY	5	11:20:00	13:00:00	First Week
5242	\N	2U1A	H108	UCC306	P	SJS	FRIDAY	5	11:20:00	13:00:00	Second Week
5243	\N	2H2C	\N	BEST-E	P	SVG	FRIDAY	8	13:50:00	15:30:00	First Week
5244	\N	2H2C	\N	BEST-E	P	RF-3	FRIDAY	8	13:50:00	15:30:00	Second Week
5245	\N	2I1C	CAD-1 LAB	BEST-E	P	MBD	FRIDAY	8	13:50:00	15:30:00	First Week
5246	\N	2I1C	CAD-1 LAB	BEST-E	P	RKS	FRIDAY	8	13:50:00	15:30:00	Second Week
1878	\N	2C2A	F314	UTA016	P	DKS	MONDAY	1	08:00:00	09:40:00	First Week
5247	\N	2C2A	B204	UTA016	P	RF8	MONDAY	1	08:00:00	09:40:00	Second Week
5248	\N	2C4B	B204	UTA016	P	RF8	MONDAY	1	08:00:00	09:40:00	First Week
5249	\N	2C6E	C212	UTA016	P	APC10	MONDAY	1	08:00:00	09:40:00	First Week
5250	\N	2X2D	B204	UTA016	P	APC15	MONDAY	5	11:20:00	13:00:00	Second Week
5251	\N	2C1D	C212	UTA016	P	RF5	MONDAY	8	13:50:00	15:30:00	Second Week
5252	\N	2Q1D	C212	UTA016	P	RF5	MONDAY	8	13:50:00	15:30:00	First Week
5253	\N	2C7D	B204	UTA016	P	APC10	MONDAY	10	15:30:00	17:10:00	First Week
5254	\N	2C7E	C202	UTA016	P	APC15	MONDAY	10	15:30:00	17:10:00	First Week
5255	\N	2Q2C	B204	UTA016	P	APC10	MONDAY	10	15:30:00	17:10:00	Second Week
5256	\N	2Q2D	C212	UTA016	P	APC15	MONDAY	10	15:30:00	17:10:00	Second Week
5257	2Q1	\N	LT401	UTA018	L	LT102	MONDAY	11	16:20:00	17:10:00	First Week
5258	2Q1	\N	LT401	UTA018	L	LT101	MONDAY	11	16:20:00	17:10:00	Second Week
5259	\N	2C5D	C212	UTA016	P	APC7	TUESDAY	1	08:00:00	09:40:00	First Week
5260	\N	2Q4A	C212	UTA016	P	APC7	TUESDAY	1	08:00:00	09:40:00	Second Week
5261	2Q1	\N	LT301	UCS303	L	B204	TUESDAY	4	10:30:00	11:20:00	First Week
5262	2Q1	\N	LT301	UCS303	L	F314	TUESDAY	4	10:30:00	11:20:00	Second Week
5263	\N	2C1E	B204	UTA016	P	RF4	TUESDAY	5	11:20:00	13:00:00	Second Week
5264	\N	2C1F	C212	UTA016	P	RF5	TUESDAY	5	11:20:00	13:00:00	Second Week
5265	\N	2Q1A	B204	UTA016	P	RF4	TUESDAY	5	11:20:00	13:00:00	First Week
5266	\N	2Q1E	C212	UTA016	P	RF5	TUESDAY	5	11:20:00	13:00:00	First Week
5494	3F1	\N	LT301	UCS531	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5495	3F1	\N	LT401	UCS548	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5496	3F1	\N	LP109	UCS532	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5497	3F1	\N	LP108	UCS534	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5498	3F1	\N	E101	UCS537	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5499	3F1	\N	LT101	UCS542	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5500	3F1	\N	LT101	UCS551	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5267	\N	2C5A	B204	UTA016	P	APC7	TUESDAY	8	13:50:00	15:30:00	First Week
5268	\N	2X1C	B204	UTA016	P	APC7	TUESDAY	8	13:50:00	15:30:00	Second Week
1538	\N	2X1D	C212	UTA016	P	AMJ	TUESDAY	8	13:50:00	15:30:00	Second Week
5269	2C3	\N	LT301	UCS303	L	B204	TUESDAY	9	14:40:00	15:30:00	First Week
5270	2C3	\N	LT301	UCS303	L	F314	TUESDAY	9	14:40:00	15:30:00	Second Week
5271	\N	2C1A	B204	UTA016	P	RF6	TUESDAY	10	15:30:00	17:10:00	Second Week
5272	\N	2C3A	B204	UTA016	P	RF6	TUESDAY	10	15:30:00	17:10:00	First Week
5273	\N	2C2B	B204	UTA016	P	APC10	WEDNESDAY	1	08:00:00	09:40:00	Second Week
5274	\N	2C7C	B204	UTA016	P	APC10	WEDNESDAY	1	08:00:00	09:40:00	First Week
5275	\N	2C3D	C212	UTA016	P	RF7	WEDNESDAY	5	11:20:00	13:00:00	First Week
5276	\N	2Q3B	C202	UTA016	P	RF7	WEDNESDAY	5	11:20:00	13:00:00	Second Week
5324	3R1	\N	E104	UHU028	L	E106	MONDAY	3	09:40:00	10:30:00	Second Week
5325	3D1	\N	E308	UEE514	L	E102	MONDAY	4	10:30:00	11:20:00	\N
5277	2C8	\N	ACTIVITY SPACE 2	UTA036	L	SK	WEDNESDAY	6	12:10:00	13:00:00	First Week
5278	2C8	\N	ACTIVITY SPACE 2	UTA036	L	SPP	WEDNESDAY	6	12:10:00	13:00:00	Second Week
5279	\N	2Q3D	F111	UCS405	T	F315	WEDNESDAY	7	13:00:00	13:50:00	First Week
5280	\N	2Q3D	F111	UCS405	T	C212	WEDNESDAY	7	13:00:00	13:50:00	Second Week
5281	\N	2C4E	C212	UTA016	P	PF2	WEDNESDAY	8	13:50:00	15:30:00	First Week
5282	\N	2Q3D	C212	UTA016	P	PF2	WEDNESDAY	8	13:50:00	15:30:00	Second Week
5283	2X2	\N	LT303	UCS303	L	F314	WEDNESDAY	9	14:40:00	15:30:00	First Week
5284	2X2	\N	LT303	UCS303	L	B204	WEDNESDAY	9	14:40:00	15:30:00	Second Week
5285	\N	2X2A	B204	UTA016	P	APC15	WEDNESDAY	10	15:30:00	17:10:00	Second Week
5286	\N	2X2C	C212	UTA016	P	APC10	WEDNESDAY	10	15:30:00	17:10:00	Second Week
5287	2C2	\N	LT102	UTA016	L	\N	WEDNESDAY	11	16:20:00	17:10:00	Second Week
5288	2C4	\N	LT101	UTA016	L	\N	WEDNESDAY	11	16:20:00	17:10:00	Second Week
5289	2C5	\N	LT101	UTA016	L	\N	WEDNESDAY	11	16:20:00	17:10:00	Second Week
5290	2X1	\N	LT102	UTA016	L	\N	WEDNESDAY	11	16:20:00	17:10:00	Second Week
5291	\N	2C6A	B204	UTA016	P	APC7	THURSDAY	1	08:00:00	09:40:00	First Week
5292	\N	2C6B	C212	UTA016	P	PF2	THURSDAY	1	08:00:00	09:40:00	First Week
5293	2C8	\N	ACTIVITY SPACE 2	UTA036	L	VPR	THURSDAY	1	08:00:00	08:50:00	First Week
5294	2C8	\N	ACTIVITY SPACE 2	UTA036	L	SPP	THURSDAY	1	08:00:00	08:50:00	Second Week
5295	\N	2Q2A	B204	UTA016	P	APC7	THURSDAY	1	08:00:00	09:40:00	Second Week
5296	\N	2Q2B	C212	UTA016	P	PF2	THURSDAY	1	08:00:00	09:40:00	Second Week
5297	2X1	\N	LT402	UAI301	L	F315	THURSDAY	2	08:50:00	09:40:00	First Week
5298	2X1	\N	LT402	UAI301	L	C212	THURSDAY	2	08:50:00	09:40:00	Second Week
5299	\N	2C3E	B204	UTA016	P	RF8	THURSDAY	3	09:40:00	11:20:00	First Week
5300	\N	2C4A	C212	UTA016	P	RF10	THURSDAY	3	09:40:00	11:20:00	First Week
5301	\N	2Q2E	B204	UTA016	P	RF8	THURSDAY	3	09:40:00	11:20:00	Second Week
5302	\N	2X1A	C212	UTA016	P	RF10	THURSDAY	3	09:40:00	11:20:00	Second Week
5303	\N	2C2E	C212	UTA016	P	APC10	THURSDAY	5	11:20:00	13:00:00	Second Week
5304	\N	2C2C	B204	UTA016	P	APC6	THURSDAY	10	15:30:00	17:10:00	Second Week
5305	\N	2C2D	C212	UTA016	P	APC7	THURSDAY	10	15:30:00	17:10:00	Second Week
5306	\N	2C7A	B204	UTA016	P	APC6	THURSDAY	10	15:30:00	17:10:00	First Week
5307	\N	2C7B	C212	UTA016	P	APC7	THURSDAY	10	15:30:00	17:10:00	First Week
5308	\N	2C4C	C212	UTA016	P	RF7	FRIDAY	1	08:00:00	09:40:00	First Week
2185	\N	2 UNSW	F315	UTA016	P	SUD	FRIDAY	1	08:00:00	09:40:00	First Week
5309	\N	2 UNSW	C212	UTA016	P	RF7	FRIDAY	1	08:00:00	09:40:00	Second Week
5310	\N	2Q1B	B204	UTA016	P	RF6	FRIDAY	1	08:00:00	09:40:00	First Week
5311	\N	2Q3E	B204	UTA016	P	RF6	FRIDAY	1	08:00:00	09:40:00	Second Week
5312	\N	2C1G	B204	UTA016	P	RF4	FRIDAY	5	11:20:00	13:00:00	Second Week
5313	\N	2C1H	C212	UTA016	P	RF3	FRIDAY	5	11:20:00	13:00:00	Second Week
5314	\N	2C5E	C212	UTA016	P	RF3	FRIDAY	5	11:20:00	13:00:00	First Week
5315	\N	2C8A	B204	UTA016	P	RF4	FRIDAY	5	11:20:00	13:00:00	First Week
5316	\N	2C6C	B204	UTA016	P	APC-6	FRIDAY	10	15:30:00	17:10:00	First Week
5317	\N	2C6D	C212	UTA016	P	APC-7	FRIDAY	10	15:30:00	17:10:00	First Week
5318	\N	2C8B	B204	UTA016	P	APC6	FRIDAY	10	15:30:00	17:10:00	Second Week
5319	\N	2X2B	F315(C212)	UTA016	P	APC7	FRIDAY	10	15:30:00	17:10:00	Second Week
5320	3D1	\N	E102	ULC601	L	E308	MONDAY	3	09:40:00	10:30:00	First Week
5321	3D1	\N	E102	ULC601	L	E102	MONDAY	3	09:40:00	10:30:00	Second Week
5322	3D1	\N	E102	ULC601	L	B301	MONDAY	3	09:40:00	10:30:00	Week 3
5323	\N	3H2C	B216	UTA024	P	AMK1	MONDAY	3	09:40:00	11:20:00	Second Week
5326	3D1	\N	E102	UEE527	L	E102	MONDAY	4	10:30:00	11:20:00	\N
5327	3D1	\N	B301	ULC303	L	E102	MONDAY	4	10:30:00	11:20:00	\N
5328	3G1	\N	F208	UBT521	L	F208	MONDAY	4	10:30:00	11:20:00	First Week
5329	3G1	\N	F208	UBT521	L	F307	MONDAY	4	10:30:00	11:20:00	Second Week
5330	3G1	\N	F307	UBT513	L	F208	MONDAY	5	11:20:00	12:10:00	Second Week
5331	3F1	\N	B309	UEC513	L	C333	MONDAY	9	14:40:00	15:30:00	First Week
5332	3F1	\N	B309	UEC513	L	C221	MONDAY	9	14:40:00	15:30:00	Second Week
5333	3F1	\N	B309	UEC513	L	L408	MONDAY	9	14:40:00	15:30:00	Week 3
5334	3F1	\N	B309	UEC513	L	L004	MONDAY	9	14:40:00	15:30:00	Week 4
5335	3F1	\N	B309	UEC513	L	L102	MONDAY	9	14:40:00	15:30:00	Week 5
5336	3F1	\N	B309	UEC513	L	LT102	MONDAY	9	14:40:00	15:30:00	Week 6
5337	3V1	\N	F202	UVD515	L	L408	MONDAY	9	14:40:00	15:30:00	First Week
5338	3V1	\N	F202	UVD515	L	L004	MONDAY	9	14:40:00	15:30:00	Second Week
5339	3V1	\N	F202	UVD515	L	L102	MONDAY	9	14:40:00	15:30:00	Week 3
5340	3V1	\N	F202	UVD515	L	LT101	MONDAY	9	14:40:00	15:30:00	Week 4
5341	\N	3O1A	C221	UEC521	P	SSK	MONDAY	10	15:30:00	17:10:00	\N
5342	\N	3O1A	C326	UNC514	P	SUR	MONDAY	10	15:30:00	17:10:00	\N
5343	\N	3O1A	L408	UCS534	P	MAN	MONDAY	10	15:30:00	17:10:00	\N
5344	\N	3O1A	L004	UCS668	P	JHB	MONDAY	10	15:30:00	17:10:00	\N
5345	\N	3O1A	L102	UCS550	P	SAL	MONDAY	10	15:30:00	17:10:00	\N
5346	3O1	\N	LT102	UCS539	L	ROS	MONDAY	10	15:30:00	16:20:00	\N
5347	\N	3F1A	C333	UEC520	P	SUK	MONDAY	10	15:30:00	17:10:00	\N
5348	3F1	\N	C221	UEC521	L	SSK	MONDAY	10	15:30:00	16:20:00	\N
5349	\N	3F1A	L408	UCS534	P	MAN	MONDAY	10	15:30:00	17:10:00	\N
5350	\N	3F1A	L004	UCS668	P	JHB	MONDAY	10	15:30:00	17:10:00	\N
5351	\N	3F1A	L102	UCS550	P	SAL	MONDAY	10	15:30:00	17:10:00	\N
5352	3F1	\N	LT102	UCS539	L	ROS	MONDAY	10	15:30:00	16:20:00	\N
5353	\N	3V1A	L408	UCS534	P	MAN	MONDAY	10	15:30:00	17:10:00	\N
5354	\N	3V1A	L004	UCS668	P	JHB	MONDAY	10	15:30:00	17:10:00	\N
5355	\N	3V1A	L102	UCS550	P	SAL	MONDAY	10	15:30:00	17:10:00	\N
5356	3V1	\N	LT101	UCS539	L	ROS	MONDAY	10	15:30:00	16:20:00	\N
5357	\N	3H1B	B216	UTA024	P	APC11	TUESDAY	1	08:00:00	09:40:00	First Week
5358	\N	3H1B	L101	UTA024	P	SAS-RA	TUESDAY	1	08:00:00	09:40:00	Second Week
4377	\N	3I1B	L101	UTA024	P	SAS-RA	TUESDAY	1	08:00:00	09:40:00	First Week
5359	\N	3I1B	B216	UTA024	P	APC11	TUESDAY	1	08:00:00	09:40:00	Second Week
5360	3G1	\N	F208	UBT515	L	F208	TUESDAY	4	10:30:00	11:20:00	First Week
5361	3G1	\N	F208	UBT515	L	F307	TUESDAY	4	10:30:00	11:20:00	Second Week
5362	3H2	\N	\N	BJS	L	B216	TUESDAY	9	14:40:00	15:30:00	First Week
5363	3H2	\N	\N	BJS	L	L101	TUESDAY	9	14:40:00	15:30:00	Second Week
5364	3H2	\N	\N	RKG	L	L101	TUESDAY	9	14:40:00	15:30:00	First Week
5365	3H2	\N	\N	RKG	L	B216	TUESDAY	9	14:40:00	15:30:00	Second Week
5366	\N	3H2A	AUTO(W121)	UME511	P	GTS	WEDNESDAY	1	08:00:00	09:40:00	First Week
5367	\N	3H2A	HT(W118A)	UME511	P	SSH	WEDNESDAY	1	08:00:00	09:40:00	Second Week
5368	\N	3O1A	C326	UNC514	P	SUR	WEDNESDAY	1	08:00:00	09:40:00	First Week
5369	\N	3O1A	C221	UNC514	P	SSK	WEDNESDAY	1	08:00:00	09:40:00	Second Week
5370	\N	3O3A	C326	UNC514	P	SUR	WEDNESDAY	1	08:00:00	09:40:00	First Week
5371	\N	3O3A	C221	UNC514	P	SSK	WEDNESDAY	1	08:00:00	09:40:00	Second Week
5372	3D1	\N	E102	UEE510	L	E308	WEDNESDAY	3	09:40:00	10:30:00	First Week
5373	3D1	\N	E102	UEE510	L	E102	WEDNESDAY	3	09:40:00	10:30:00	Second Week
5374	3D1	\N	E102	UEE510	L	B301	WEDNESDAY	3	09:40:00	10:30:00	Week 3
5375	3D1	\N	E308	UEE514	L	E102	WEDNESDAY	4	10:30:00	11:20:00	\N
5376	3D1	\N	E102	UEE527	L	E102	WEDNESDAY	4	10:30:00	11:20:00	\N
5377	3D1	\N	B301	ULC303	L	E102	WEDNESDAY	4	10:30:00	11:20:00	\N
5378	3H1	\N	F107	UME411	L	LT101	WEDNESDAY	5	11:20:00	12:10:00	First Week
5379	3H1	\N	F107	UME411	L	LT102	WEDNESDAY	5	11:20:00	12:10:00	Second Week
5380	3H1	\N	F107	UME411	L	B303	WEDNESDAY	5	11:20:00	12:10:00	Week 3
5381	3H1	\N	F107	UME411	L	F201	WEDNESDAY	5	11:20:00	12:10:00	Week 4
5382	3H1	\N	LT101	UCS002	L	LT101	WEDNESDAY	6	12:10:00	13:00:00	\N
5383	3H1	\N	LT102	UTD004	L	LT101	WEDNESDAY	6	12:10:00	13:00:00	\N
5384	3H1	\N	B303	UHU016	L	LT101	WEDNESDAY	6	12:10:00	13:00:00	\N
5385	3H1	\N	F201	UMA069	L	LT101	WEDNESDAY	6	12:10:00	13:00:00	\N
5386	3S1	\N	B208	ULC512	L	B301	WEDNESDAY	8	13:50:00	14:40:00	\N
5387	3S1	\N	B301	ULC513	L	B301	WEDNESDAY	8	13:50:00	14:40:00	\N
5388	3H1	\N	F107	UTA024	L	AUTO(W121)	WEDNESDAY	9	14:40:00	15:30:00	First Week
5389	3H1	\N	F107	UTA024	L	HT(W118A)	WEDNESDAY	9	14:40:00	15:30:00	Second Week
5390	\N	3H1A	AUTO(W121)	UME511	P	SSD	WEDNESDAY	10	15:30:00	17:10:00	First Week
5391	\N	3H1A	HT(W118A)	UME511	P	SSH	WEDNESDAY	10	15:30:00	17:10:00	Second Week
5392	\N	3H1B	AUTO(W121)	UME511	P	SSD	WEDNESDAY	10	15:30:00	17:10:00	First Week
5393	\N	3H1B	HT(W118A)	UME511	P	SSH	WEDNESDAY	10	15:30:00	17:10:00	Second Week
5394	3O2	\N	B305	UNC503	L	LT101	WEDNESDAY	11	16:20:00	17:10:00	First Week
5395	3O2	\N	B305	UNC503	L	ROS	WEDNESDAY	11	16:20:00	17:10:00	Second Week
5396	3F1	\N	B309	UEC750	L	LT101	WEDNESDAY	11	16:20:00	17:10:00	First Week
5397	3F1	\N	B309	UEC750	L	ROS	WEDNESDAY	11	16:20:00	17:10:00	Second Week
5398	3H1	\N	LT101	UCS002	L	LT101	THURSDAY	1	08:00:00	08:50:00	\N
5399	3H1	\N	LT102	UTD004	L	LT101	THURSDAY	1	08:00:00	08:50:00	\N
5400	3H1	\N	B303	UHU016	L	LT101	THURSDAY	1	08:00:00	08:50:00	\N
5401	3H1	\N	F201	UMA069	L	LT101	THURSDAY	1	08:00:00	08:50:00	\N
5402	3R1	\N	LP105	UHUXX2	L	E106	THURSDAY	2	08:50:00	09:40:00	First Week
5403	3R1	\N	LP105	UHUXX2	L	E104	THURSDAY	2	08:50:00	09:40:00	Second Week
5404	3G1	\N	F202	UBT513	L	F208	THURSDAY	3	09:40:00	10:30:00	Second Week
5405	3R1	\N	E106	UHU028	L	E106	THURSDAY	3	09:40:00	10:30:00	First Week
5406	3R1	\N	E104	UHU028	L	E101	THURSDAY	3	09:40:00	10:30:00	Second Week
5407	3R1	\N	E101	UCT513	L	SS-1 (L201)	THURSDAY	4	10:30:00	11:20:00	Second Week
5408	3O1	\N	B308	UEC502	L	B305	THURSDAY	4	10:30:00	11:20:00	First Week
5409	3O1	\N	B308	UEC502	L	B308	THURSDAY	4	10:30:00	11:20:00	Second Week
5410	3O1	\N	B308	UEC502	L	F204	THURSDAY	4	10:30:00	11:20:00	Week 3
5411	3O1	\N	B308	UEC502	L	LT301	THURSDAY	4	10:30:00	11:20:00	Week 4
5412	3O1	\N	B308	UEC502	L	LT401	THURSDAY	4	10:30:00	11:20:00	Week 5
5413	3O1	\N	B308	UEC502	L	LP109	THURSDAY	4	10:30:00	11:20:00	Week 6
5414	3O1	\N	B308	UEC502	L	LP108	THURSDAY	4	10:30:00	11:20:00	Week 7
5415	3O1	\N	B308	UEC502	L	E101	THURSDAY	4	10:30:00	11:20:00	Week 8
5416	3O1	\N	B308	UEC502	L	LT101	THURSDAY	4	10:30:00	11:20:00	Week 10
5417	3O1	\N	B308	UEC502	L	LT102	THURSDAY	4	10:30:00	11:20:00	Week 11
5418	3O1	\N	B308	UEC502	L	E104	THURSDAY	4	10:30:00	11:20:00	Week 12
5419	3O1	\N	B308	UEC502	L	T106	THURSDAY	4	10:30:00	11:20:00	Week 13
5420	3F1	\N	B309	UEC502	L	B305	THURSDAY	4	10:30:00	11:20:00	First Week
5421	3F1	\N	B309	UEC502	L	B309	THURSDAY	4	10:30:00	11:20:00	Second Week
5422	3F1	\N	B309	UEC502	L	LT301	THURSDAY	4	10:30:00	11:20:00	Week 3
5423	3F1	\N	B309	UEC502	L	LT401	THURSDAY	4	10:30:00	11:20:00	Week 4
5424	3F1	\N	B309	UEC502	L	LP109	THURSDAY	4	10:30:00	11:20:00	Week 5
5425	3F1	\N	B309	UEC502	L	LP108	THURSDAY	4	10:30:00	11:20:00	Week 6
5426	3F1	\N	B309	UEC502	L	E101	THURSDAY	4	10:30:00	11:20:00	Week 7
5427	3F1	\N	B309	UEC502	L	LT101	THURSDAY	4	10:30:00	11:20:00	Week 9
5428	3F1	\N	B309	UEC502	L	LT102	THURSDAY	4	10:30:00	11:20:00	Week 10
5429	3F1	\N	B309	UEC502	L	E104	THURSDAY	4	10:30:00	11:20:00	Week 11
5430	3F1	\N	B309	UEC502	L	T106	THURSDAY	4	10:30:00	11:20:00	Week 12
5431	3V1	\N	F204	UVD501	L	LT301	THURSDAY	4	10:30:00	11:20:00	First Week
5432	3V1	\N	F204	UVD501	L	LT401	THURSDAY	4	10:30:00	11:20:00	Second Week
5433	3V1	\N	F204	UVD501	L	LP109	THURSDAY	4	10:30:00	11:20:00	Week 3
5434	3V1	\N	F204	UVD501	L	LP108	THURSDAY	4	10:30:00	11:20:00	Week 4
5435	3V1	\N	F204	UVD501	L	E101	THURSDAY	4	10:30:00	11:20:00	Week 5
5436	3V1	\N	F204	UVD501	L	LT101	THURSDAY	4	10:30:00	11:20:00	Week 7
5437	3V1	\N	F204	UVD501	L	LT102	THURSDAY	4	10:30:00	11:20:00	Week 8
5438	3V1	\N	F204	UVD501	L	E104	THURSDAY	4	10:30:00	11:20:00	Week 9
5439	3V1	\N	F204	UVD501	L	T106	THURSDAY	4	10:30:00	11:20:00	Week 10
5440	\N	3D1A	RT LAB(H219A)	UEE451	P	RT LAB(H219A)	THURSDAY	5	11:20:00	13:00:00	First Week
5441	\N	3D1A	RT LAB(H219A)	UEE451	P	E102	THURSDAY	5	11:20:00	13:00:00	Second Week
5442	\N	3D1A	RT LAB(H219A)	UEE451	P	B301	THURSDAY	5	11:20:00	13:00:00	Week 3
5443	3O1	\N	B305	UEC521	L	B305	THURSDAY	5	11:20:00	12:10:00	\N
5444	3O1	\N	B308	UNC514	L	B308	THURSDAY	5	11:20:00	12:10:00	\N
5445	3O1	\N	F204	UEC518	L	F204	THURSDAY	5	11:20:00	12:10:00	\N
5446	3O1	\N	LT301	UCS531	L	LT301	THURSDAY	5	11:20:00	12:10:00	\N
5447	3O1	\N	LT401	UCS548	L	LT401	THURSDAY	5	11:20:00	12:10:00	\N
5448	3O1	\N	LP109	UCS532	L	LP109	THURSDAY	5	11:20:00	12:10:00	\N
5449	3O1	\N	LP108	UCS534	L	LP108	THURSDAY	5	11:20:00	12:10:00	\N
5450	3O1	\N	E101	UCS537	L	E101	THURSDAY	5	11:20:00	12:10:00	\N
5451	3O1	\N	LT101	UCS542	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5452	3O1	\N	LT101	UCS551	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5453	3O1	\N	LT102	UCS668	L	LT102	THURSDAY	5	11:20:00	12:10:00	\N
5454	3O1	\N	E104	UCS550	L	E104	THURSDAY	5	11:20:00	12:10:00	\N
5455	3O1	\N	T106	UMC513	L	T106	THURSDAY	5	11:20:00	12:10:00	\N
5456	3F1	\N	B305	UEC521	L	B305	THURSDAY	5	11:20:00	12:10:00	\N
5457	3F1	\N	B309	UEC520	L	B309	THURSDAY	5	11:20:00	12:10:00	\N
5458	3F1	\N	LT301	UCS531	L	LT301	THURSDAY	5	11:20:00	12:10:00	\N
5459	3F1	\N	LT401	UCS548	L	LT401	THURSDAY	5	11:20:00	12:10:00	\N
5460	3F1	\N	LP109	UCS532	L	LP109	THURSDAY	5	11:20:00	12:10:00	\N
5461	3F1	\N	LP108	UCS534	L	LP108	THURSDAY	5	11:20:00	12:10:00	\N
5462	3F1	\N	E101	UCS537	L	E101	THURSDAY	5	11:20:00	12:10:00	\N
5463	3F1	\N	LT101	UCS542	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5464	3F1	\N	LT101	UCS551	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5465	3F1	\N	LT102	UCS668	L	LT102	THURSDAY	5	11:20:00	12:10:00	\N
5466	3F1	\N	E104	UCS550	L	E104	THURSDAY	5	11:20:00	12:10:00	\N
5467	3F1	\N	T106	UMC513	L	T106	THURSDAY	5	11:20:00	12:10:00	\N
5468	3V1	\N	LT301	UCS531	L	LT301	THURSDAY	5	11:20:00	12:10:00	\N
5469	3V1	\N	LT401	UCS548	L	LT401	THURSDAY	5	11:20:00	12:10:00	\N
5470	3V1	\N	LP109	UCS532	L	LP109	THURSDAY	5	11:20:00	12:10:00	\N
5471	3V1	\N	LP108	UCS534	L	LP108	THURSDAY	5	11:20:00	12:10:00	\N
5472	3V1	\N	E101	UCS537	L	E101	THURSDAY	5	11:20:00	12:10:00	\N
5473	3V1	\N	LT101	UCS542	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5474	3V1	\N	LT101	UCS551	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5475	3V1	\N	LT102	UCS668	L	LT102	THURSDAY	5	11:20:00	12:10:00	\N
5476	3V1	\N	E104	UCS550	L	E104	THURSDAY	5	11:20:00	12:10:00	\N
5477	3V1	\N	T106	UMC513	L	T106	THURSDAY	5	11:20:00	12:10:00	\N
5478	\N	3D1A	RT LAB(H219A)	UEE514	P	\N	THURSDAY	6	12:10:00	13:50:00	\N
5479	3D1	\N	E102	UEE527	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5480	3D1	\N	B301	ULC301	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5481	3O1	\N	B308	UNC514	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5482	3O1	\N	F204	UEC518	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5483	3O1	\N	LT301	UCS531	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5484	3O1	\N	LT401	UCS548	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5485	3O1	\N	LP109	UCS532	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5486	3O1	\N	LP108	UCS534	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5487	3O1	\N	E101	UCS537	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5488	3O1	\N	LT101	UCS542	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5489	3O1	\N	LT101	UCS551	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5490	3O1	\N	LT102	UCS668	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5491	3O1	\N	E104	UCS550	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5492	3O1	\N	T106	UMC513	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5493	3F1	\N	B309	UEC520	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5501	3F1	\N	LT102	UCS668	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5502	3F1	\N	E104	UCS550	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5503	3F1	\N	T106	UMC513	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5504	3V1	\N	LT401	UCS548	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5505	3V1	\N	LP109	UCS532	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5506	3V1	\N	LP108	UCS534	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5507	3V1	\N	E101	UCS537	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5508	3V1	\N	LT101	UCS542	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5509	3V1	\N	LT101	UCS551	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5510	3V1	\N	LT102	UCS668	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5511	3V1	\N	E104	UCS550	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5512	3V1	\N	T106	UMC513	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5513	\N	3R1A	\N	M	T	IOT(L302)	THURSDAY	9	14:40:00	15:30:00	First Week
5514	\N	3R1A	\N	M	T	ML(L009)	THURSDAY	9	14:40:00	15:30:00	Second Week
5515	\N	3R1A	IOT(L302)	UCT512	P	SAM	THURSDAY	10	15:30:00	17:10:00	First Week
5516	\N	3R1A	ML(L009)	UCT512	P	SB	THURSDAY	10	15:30:00	17:10:00	Second Week
5517	\N	3H1A	B216	UTA024	P	PF2	FRIDAY	1	08:00:00	09:40:00	First Week
5518	\N	3I1A	B216	UTA024	P	PF2	FRIDAY	1	08:00:00	09:40:00	Second Week
5519	\N	3H2B	AUTO(W121)	UME511	P	DK	FRIDAY	3	09:40:00	11:20:00	First Week
5520	\N	3H2B	HT(W118A)	UME511	P	SSH	FRIDAY	3	09:40:00	11:20:00	Second Week
5521	\N	3H2C	AUTO(W121)	UME511	P	DK	FRIDAY	3	09:40:00	11:20:00	First Week
5522	\N	3H2C	HT(W118A)	UME511	P	SSH	FRIDAY	3	09:40:00	11:20:00	Second Week
5523	3R1	\N	E106	UHU030	L	E106	FRIDAY	3	09:40:00	10:30:00	First Week
5524	3R1	\N	E106	UHU030	L	E101	FRIDAY	3	09:40:00	10:30:00	Second Week
5525	\N	3H1C	AUTO(W121)	UME511	P	GTS	FRIDAY	8	13:50:00	15:30:00	First Week
5526	\N	3H1C	HT(W118A)	UME511	P	MDM	FRIDAY	8	13:50:00	15:30:00	Second Week
5527	\N	3S1A	PSS(H220)	ULC512	P	RVK	FRIDAY	9	14:40:00	16:20:00	\N
5528	\N	3S1A	NETWORK(H223)	ULC512	P	TA9	FRIDAY	9	14:40:00	16:20:00	\N
5529	\N	3S1A	IOT(D206B)	ULC513	P	DND	FRIDAY	9	14:40:00	16:20:00	\N
5530	\N	3S1A	BMC(C323)	ULC513	P	TA4	FRIDAY	9	14:40:00	16:20:00	\N
5531	3O1	\N	B308	UEC716	L	C326	FRIDAY	9	14:40:00	15:30:00	First Week
5532	3O1	\N	B308	UEC716	L	C221	FRIDAY	9	14:40:00	15:30:00	Second Week
5533	3O1	\N	B308	UEC716	L	C202	FRIDAY	9	14:40:00	15:30:00	Week 3
5534	\N	3F1A	\N	PK	P	C221	FRIDAY	9	14:40:00	16:20:00	First Week
5535	\N	3F1A	\N	PK	P	C333	FRIDAY	9	14:40:00	16:20:00	Second Week
5536	\N	3H1C	L101	UTA024	P	SAS-RA	FRIDAY	10	15:30:00	17:10:00	Second Week
5537	\N	3I1C	B216	UTA024	P	AMK1	FRIDAY	10	15:30:00	17:10:00	Second Week
5538	\N	3O1A	C326	UNC514	P	SUR	FRIDAY	10	15:30:00	17:10:00	\N
5539	\N	3O1A	C221	UEC521	P	SSK	FRIDAY	10	15:30:00	17:10:00	\N
5540	\N	3O1A	C202	UEC518	P	NS	FRIDAY	10	15:30:00	17:10:00	\N
5541	\N	3F1A	C221	UEC521	P	SSK	FRIDAY	10	15:30:00	17:10:00	First Week
5542	\N	3F1A	C333	UEC521	P	SUK	FRIDAY	10	15:30:00	17:10:00	Second Week
5543	3C5	\N	LT303	UCS421	L	L302	MONDAY	4	10:30:00	11:20:00	First Week
5544	3C5	\N	LT303	UCS421	L	LL313	MONDAY	4	10:30:00	11:20:00	Second Week
5545	\N	3C5A	L302	UCS531	P	VPS	MONDAY	5	11:20:00	13:00:00	First Week
5546	\N	3C5A	LL313	UCS531	P	PTK-RA	MONDAY	5	11:20:00	13:00:00	Second Week
5547	3C6	\N	LP105	UCS615	L	L002	MONDAY	9	14:40:00	15:30:00	First Week
5548	3C6	\N	LP105	UCS615	L	L004	MONDAY	9	14:40:00	15:30:00	Second Week
5549	3C6	\N	LP105	UCS615	L	L102	MONDAY	9	14:40:00	15:30:00	Week 3
5550	3C6	\N	LP105	UCS615	L	LT102	MONDAY	9	14:40:00	15:30:00	Week 4
5551	3P1	\N	T106	UCS503	L	L302	MONDAY	9	14:40:00	15:30:00	First Week
5552	3P1	\N	T106	UCS503	L	L002	MONDAY	9	14:40:00	15:30:00	Second Week
5553	3P1	\N	T106	UCS503	L	L009	MONDAY	9	14:40:00	15:30:00	Week 3
5554	3P1	\N	T106	UCS503	L	---	MONDAY	9	14:40:00	15:30:00	Week 4
5555	3P1	\N	T106	UCS503	L	L409	MONDAY	9	14:40:00	15:30:00	Week 5
5556	3P1	\N	T106	UCS503	L	L106	MONDAY	9	14:40:00	15:30:00	Week 6
5557	3P1	\N	T106	UCS503	L	L206	MONDAY	9	14:40:00	15:30:00	Week 7
5558	3P1	\N	T106	UCS503	L	L004	MONDAY	9	14:40:00	15:30:00	Week 8
5559	3P1	\N	T106	UCS503	L	L102	MONDAY	9	14:40:00	15:30:00	Week 9
5560	3P1	\N	T106	UCS503	L	LT102	MONDAY	9	14:40:00	15:30:00	Week 10
5561	3P1	\N	T106	UCS503	L	LP108	MONDAY	9	14:40:00	15:30:00	Week 11
5562	\N	3C1A	L408	UCS534	P	MAN	MONDAY	10	15:30:00	17:10:00	\N
5563	\N	3C1A	L004	UCS668	P	JHB	MONDAY	10	15:30:00	17:10:00	\N
5564	\N	3C1A	L102	UCS550	P	SAL	MONDAY	10	15:30:00	17:10:00	\N
5565	3C1	\N	LT102	UCS539	L	ROS	MONDAY	10	15:30:00	16:20:00	\N
5566	\N	3C2A	L408	UCS534	P	MAN	MONDAY	10	15:30:00	17:10:00	\N
5567	\N	3C2A	L004	UCS668	P	JHB	MONDAY	10	15:30:00	17:10:00	\N
5568	\N	3C2A	L102	UCS550	P	SAL	MONDAY	10	15:30:00	17:10:00	\N
5569	3C2	\N	LT102	UCS539	L	ROS	MONDAY	10	15:30:00	16:20:00	\N
5570	\N	3C3A	L408	UCS534	P	MAN	MONDAY	10	15:30:00	17:10:00	\N
5571	\N	3C3A	L004	UCS668	P	JHB	MONDAY	10	15:30:00	17:10:00	\N
5572	\N	3C3A	L102	UCS550	P	SAL	MONDAY	10	15:30:00	17:10:00	\N
5573	3C3	\N	LT102	UCS539	L	ROS	MONDAY	10	15:30:00	16:20:00	\N
5574	\N	3C4A	L004	UCS668	P	JHB	MONDAY	10	15:30:00	17:10:00	\N
5575	\N	3C4A	L102	UCS550	P	SAL	MONDAY	10	15:30:00	17:10:00	\N
5576	3C4	\N	LT102	UCS539	L	ROS	MONDAY	10	15:30:00	16:20:00	\N
5577	\N	3C5A	L002	UCS532	P	ST	MONDAY	10	15:30:00	17:10:00	\N
5578	\N	3C5A	L004	UCS668	P	JHB	MONDAY	10	15:30:00	17:10:00	\N
5579	\N	3C5A	L102	UCS550	P	SAL	MONDAY	10	15:30:00	17:10:00	\N
5580	3C5	\N	LT102	UCS539	L	ROS	MONDAY	10	15:30:00	16:20:00	\N
5581	\N	3C6A	L002	UCS532	P	ST	MONDAY	10	15:30:00	17:10:00	\N
5582	\N	3C6A	L004	UCS668	P	JHB	MONDAY	10	15:30:00	17:10:00	\N
5583	\N	3C6A	L102	UCS550	P	SAL	MONDAY	10	15:30:00	17:10:00	\N
5584	3C6	\N	LT102	UCS539	L	ROS	MONDAY	10	15:30:00	16:20:00	\N
5585	\N	3C7A	L002	UCS532	P	ST	MONDAY	10	15:30:00	17:10:00	\N
5586	\N	3C7A	L004	UCS668	P	JHB	MONDAY	10	15:30:00	17:10:00	\N
5587	\N	3C7A	L102	UCS550	P	SAL	MONDAY	10	15:30:00	17:10:00	\N
5589	\N	3C81A	L002	UCS532	P	ST	MONDAY	10	15:30:00	17:10:00	\N
5590	\N	3C81A	L408	UCS534	P	MAN	MONDAY	10	15:30:00	17:10:00	\N
5591	\N	3C81A	L004	UCS668	P	JHB	MONDAY	10	15:30:00	17:10:00	\N
5592	\N	3C81A	L102	UCS550	P	SAL	MONDAY	10	15:30:00	17:10:00	\N
5588	3C7	\N	LT102	UCS539	L	ROS	MONDAY	10	15:30:00	16:20:00	\N
5593	\N	3Q1A	L430	UCS531	P	SAM	MONDAY	10	15:30:00	17:10:00	\N
5594	\N	3Q1A	L429	UCS532	P	PRK-RA	MONDAY	10	15:30:00	17:10:00	\N
5595	\N	3Q1A	L308	UCS548	P	ANT-CRA	MONDAY	10	15:30:00	17:10:00	\N
5596	\N	3Q1A	---	UMC513	P	---	MONDAY	10	15:30:00	17:10:00	\N
5597	\N	3Q1A	L409	UCS534	P	KNK-RA	MONDAY	10	15:30:00	17:10:00	\N
5598	\N	3Q1A	L106	UCS537	P	GS	MONDAY	10	15:30:00	17:10:00	\N
5599	\N	3Q1A	L206	UCS542	P	MKB	MONDAY	10	15:30:00	17:10:00	\N
5600	\N	3Q1A	L004	UCS668	P	JHB	MONDAY	10	15:30:00	17:10:00	\N
5601	\N	3Q1A	L102	UCS550	P	SAL	MONDAY	10	15:30:00	17:10:00	\N
5603	\N	3Q1A	LP108	UCS551	P	JS	MONDAY	10	15:30:00	17:10:00	\N
5604	\N	3Q1E	L402	UCS531	P	ISN-RA	MONDAY	10	15:30:00	17:10:00	\N
5605	\N	3Q1E	L429	UCS532	P	PRK-RA	MONDAY	10	15:30:00	17:10:00	\N
5606	\N	3Q1E	L313	UCS548	P	SAK-CRA	MONDAY	10	15:30:00	17:10:00	\N
5607	\N	3Q1E	---	UMC513	P	---	MONDAY	10	15:30:00	17:10:00	\N
5608	\N	3Q1E	L409	UCS534	P	KNK-RA	MONDAY	10	15:30:00	17:10:00	\N
5609	\N	3Q1E	L106	UCS537	P	GS	MONDAY	10	15:30:00	17:10:00	\N
5610	\N	3Q1E	L206	UCS542	P	MKB	MONDAY	10	15:30:00	17:10:00	\N
5611	\N	3Q1E	L004	UCS668	P	JHB	MONDAY	10	15:30:00	17:10:00	\N
5612	\N	3Q1E	L102	UCS550	P	SAL	MONDAY	10	15:30:00	17:10:00	\N
5602	3Q1	\N	LT102	UCS539	L	ROS	MONDAY	10	15:30:00	16:20:00	\N
5613	\N	3Q1E	LP108	UCS551	P	JS	MONDAY	10	15:30:00	17:10:00	\N
5614	\N	3Q2A	L429	UCS532	P	PRK-RA	MONDAY	10	15:30:00	17:10:00	\N
5615	\N	3Q2A	L313	UCS548	P	SAK-CRA	MONDAY	10	15:30:00	17:10:00	\N
5616	\N	3Q2A	L409	UCS534	P	KNK-RA	MONDAY	10	15:30:00	17:10:00	\N
5617	\N	3Q2A	L106	UCS537	P	GS	MONDAY	10	15:30:00	17:10:00	\N
5618	\N	3Q2A	L004	UCS668	P	JHB	MONDAY	10	15:30:00	17:10:00	\N
5619	\N	3Q2A	L102	UCS550	P	SAL	MONDAY	10	15:30:00	17:10:00	\N
5621	\N	3Q2C	L429	UCS532	P	PRK-RA	MONDAY	10	15:30:00	17:10:00	\N
5622	\N	3Q2C	L312	UCS548	P	SHV	MONDAY	10	15:30:00	17:10:00	\N
5623	\N	3Q2C	L409	UCS534	P	KNK-RA	MONDAY	10	15:30:00	17:10:00	\N
5624	\N	3Q2C	L106	UCS537	P	GS	MONDAY	10	15:30:00	17:10:00	\N
5625	\N	3Q2C	L004	UCS668	P	JHB	MONDAY	10	15:30:00	17:10:00	\N
5626	\N	3Q2C	L102	UCS550	P	SAL	MONDAY	10	15:30:00	17:10:00	\N
5620	3Q2	\N	LT102	UCS539	L	ROS	MONDAY	10	15:30:00	16:20:00	\N
5627	\N	3Q3A	L402	UCS531	P	ISN-RA	MONDAY	10	15:30:00	17:10:00	\N
5628	\N	3Q3A	L429	UCS532	P	PRK-RA	MONDAY	10	15:30:00	17:10:00	\N
5629	\N	3Q3A	L301	UCS548	P	\N	MONDAY	10	15:30:00	17:10:00	\N
5630	\N	3Q3A	---	UMC513	P	---	MONDAY	10	15:30:00	17:10:00	\N
5631	\N	3Q3A	L409	UCS534	P	KNK-RA	MONDAY	10	15:30:00	17:10:00	\N
5632	\N	3Q3A	L106	UCS537	P	GS	MONDAY	10	15:30:00	17:10:00	\N
5633	\N	3Q3A	L004	UCS668	P	JHB	MONDAY	10	15:30:00	17:10:00	\N
5634	\N	3Q3A	L102	UCS550	P	SAL	MONDAY	10	15:30:00	17:10:00	\N
5635	3Q3	\N	LT102	UCS539	L	ROS	MONDAY	10	15:30:00	16:20:00	\N
5636	\N	3P1A	L302	UCS531	P	VPS	MONDAY	10	15:30:00	17:10:00	\N
5637	\N	3P1A	L002	UCS532	P	ST	MONDAY	10	15:30:00	17:10:00	\N
5638	\N	3P1A	L009	UCS548	P	PTK-RA	MONDAY	10	15:30:00	17:10:00	\N
5639	\N	3P1A	---	UMC513	P	---	MONDAY	10	15:30:00	17:10:00	\N
5640	\N	3P1A	L409	UCS534	P	KNK-RA	MONDAY	10	15:30:00	17:10:00	\N
5641	\N	3P1A	L106	UCS537	P	GS	MONDAY	10	15:30:00	17:10:00	\N
5642	\N	3P1A	L206	UCS542	P	MKB	MONDAY	10	15:30:00	17:10:00	\N
5643	\N	3P1A	L004	UCS668	P	JHB	MONDAY	10	15:30:00	17:10:00	\N
5644	\N	3P1A	L102	UCS550	P	SAL	MONDAY	10	15:30:00	17:10:00	\N
5646	\N	3P1A	LP108	UCS551	P	JS	MONDAY	10	15:30:00	17:10:00	\N
5647	\N	3P1C	L302	UCS531	P	VPS	MONDAY	10	15:30:00	17:10:00	\N
5648	\N	3P1C	L002	UCS532	P	ST	MONDAY	10	15:30:00	17:10:00	\N
5649	\N	3P1C	L307	UCS548	P	SEM-CRA	MONDAY	10	15:30:00	17:10:00	\N
5650	\N	3P1C	---	UMC513	P	---	MONDAY	10	15:30:00	17:10:00	\N
5651	\N	3P1C	L409	UCS534	P	KNK-RA	MONDAY	10	15:30:00	17:10:00	\N
5652	\N	3P1C	L106	UCS537	P	GS	MONDAY	10	15:30:00	17:10:00	\N
5653	\N	3P1C	L206	UCS542	P	MKB	MONDAY	10	15:30:00	17:10:00	\N
5654	\N	3P1C	L004	UCS668	P	JHB	MONDAY	10	15:30:00	17:10:00	\N
5655	\N	3P1C	L102	UCS550	P	SAL	MONDAY	10	15:30:00	17:10:00	\N
5645	3P1	\N	LT102	UCS539	L	ROS	MONDAY	10	15:30:00	16:20:00	\N
5656	\N	3P1C	LP108	UCS551	P	JS	MONDAY	10	15:30:00	17:10:00	\N
5657	\N	3Q4A	L302	UCS531	P	VPS	MONDAY	10	15:30:00	17:10:00	\N
5658	\N	3Q4A	L002	UCS532	P	ST	MONDAY	10	15:30:00	17:10:00	\N
5659	\N	3Q4A	L307	UCS548	P	SEM-CRA	MONDAY	10	15:30:00	17:10:00	\N
5660	\N	3Q4A	---	UMC513	P	---	MONDAY	10	15:30:00	17:10:00	\N
5661	\N	3Q4A	L409	UCS534	P	KNK-RA	MONDAY	10	15:30:00	17:10:00	\N
5662	\N	3Q4A	L106	UCS537	P	GS	MONDAY	10	15:30:00	17:10:00	\N
5663	\N	3Q4A	L206	UCS542	P	MKB	MONDAY	10	15:30:00	17:10:00	\N
5664	\N	3Q4A	L004	UCS668	P	JHB	MONDAY	10	15:30:00	17:10:00	\N
5665	\N	3Q4A	L102	UCS550	P	SAL	MONDAY	10	15:30:00	17:10:00	\N
5666	LEET	\N	LT102	UCS539	L	ROS	MONDAY	10	15:30:00	16:20:00	\N
5667	\N	3X1A	L208	UCS531	P	ANS	MONDAY	10	15:30:00	17:10:00	\N
5668	\N	3X1A	L002	UCS532	P	ST	MONDAY	10	15:30:00	17:10:00	\N
5669	\N	3X1A	---	UMC513	P	---	MONDAY	10	15:30:00	17:10:00	\N
5670	\N	3X1A	L408	UCS534	P	MAN	MONDAY	10	15:30:00	17:10:00	\N
5671	\N	3X1A	L106	UCS537	P	GS	MONDAY	10	15:30:00	17:10:00	\N
5672	\N	3X1A	L206	UCS542	P	MKB	MONDAY	10	15:30:00	17:10:00	\N
5673	\N	3X1A	L011	UCS668	P	SHI-RA	MONDAY	10	15:30:00	17:10:00	\N
5674	\N	3X1A	L102	UCS550	P	SAL	MONDAY	10	15:30:00	17:10:00	\N
5675	3X1	\N	LT102	UCS539	L	ROS	MONDAY	10	15:30:00	16:20:00	\N
5676	\N	3Q2A	L430	UCS531	P	ISN-RAGUK-RA	TUESDAY	1	08:00:00	09:40:00	\N
5677	\N	3Q2A	L402	UCS542	P	JS	TUESDAY	1	08:00:00	09:40:00	\N
5678	\N	3Q2A	LP108	UCS551	P	ISN-RAGUK-RA	TUESDAY	1	08:00:00	09:40:00	\N
5679	\N	3Q3A	L402	UCS542	P	GUK-RA	TUESDAY	1	08:00:00	09:40:00	First Week
5680	\N	3Q3A	LP108	UCS542	P	JS	TUESDAY	1	08:00:00	09:40:00	Second Week
5681	\N	3C1A	L402	UCS531	P	ANS	WEDNESDAY	1	08:00:00	09:40:00	\N
5682	\N	3C1A	L002	UCS532	P	ST	WEDNESDAY	1	08:00:00	09:40:00	\N
5683	\N	3C1A	L009	UCS548	P	SHV	WEDNESDAY	1	08:00:00	09:40:00	\N
5684	\N	3C1A	---	UMC513	P	---	WEDNESDAY	1	08:00:00	09:40:00	\N
5685	\N	3C1A	L106	UCS537	P	GS	WEDNESDAY	1	08:00:00	09:40:00	\N
5686	\N	3C1A	L206	UCS542	P	MKB	WEDNESDAY	1	08:00:00	09:40:00	\N
5687	\N	3C1A	LP108	UCS551	P	JS	WEDNESDAY	1	08:00:00	09:40:00	\N
5688	\N	3C1E	L409	UCS531	P	SAM	WEDNESDAY	1	08:00:00	09:40:00	\N
5689	\N	3C1E	L002	UCS532	P	ST	WEDNESDAY	1	08:00:00	09:40:00	\N
5690	\N	3C1E	L313	UCS548	P	DET	WEDNESDAY	1	08:00:00	09:40:00	\N
5691	\N	3C1E	---	UMC513	P	---	WEDNESDAY	1	08:00:00	09:40:00	\N
5692	\N	3C1E	L106	UCS537	P	GS	WEDNESDAY	1	08:00:00	09:40:00	\N
5693	\N	3C1E	L206	UCS542	P	MKB	WEDNESDAY	1	08:00:00	09:40:00	\N
5694	\N	3C1E	LP108	UCS551	P	JS	WEDNESDAY	1	08:00:00	09:40:00	\N
5695	\N	3C2A	L302	UCS531	P	VPS	WEDNESDAY	1	08:00:00	09:40:00	\N
5696	\N	3C2A	L002	UCS532	P	ST	WEDNESDAY	1	08:00:00	09:40:00	\N
5697	\N	3C2A	L307	UCS548	P	PTK-RA	WEDNESDAY	1	08:00:00	09:40:00	\N
5698	\N	3C2A	---	UMC513	P	---	WEDNESDAY	1	08:00:00	09:40:00	\N
5699	\N	3C2A	L106	UCS537	P	GS	WEDNESDAY	1	08:00:00	09:40:00	\N
5700	\N	3C2A	L207	UCS542	P	GUK-RA	WEDNESDAY	1	08:00:00	09:40:00	\N
5701	\N	3C2A	LP108	UCS551	P	JS	WEDNESDAY	1	08:00:00	09:40:00	\N
5702	\N	3C2C	L302	UCS531	P	VPS	WEDNESDAY	1	08:00:00	09:40:00	\N
5703	\N	3C2C	L002	UCS532	P	ST	WEDNESDAY	1	08:00:00	09:40:00	\N
5704	\N	3C2C	L308	UCS548	P	SEM-CRA	WEDNESDAY	1	08:00:00	09:40:00	\N
5705	\N	3C2C	---	UMC513	P	---	WEDNESDAY	1	08:00:00	09:40:00	\N
5706	\N	3C2C	L106	UCS537	P	GS	WEDNESDAY	1	08:00:00	09:40:00	\N
5707	\N	3C2C	L207	UCS542	P	GUK-RA	WEDNESDAY	1	08:00:00	09:40:00	\N
5708	\N	3C2C	LP108	UCS551	P	JS	WEDNESDAY	1	08:00:00	09:40:00	\N
5709	\N	3C3A	L408	UCS531	P	ISN-RA	WEDNESDAY	1	08:00:00	09:40:00	\N
5710	\N	3C3A	L002	UCS532	P	ST	WEDNESDAY	1	08:00:00	09:40:00	\N
5711	\N	3C3A	L312	UCS548	P	ANT-CRA	WEDNESDAY	1	08:00:00	09:40:00	\N
5712	\N	3C3A	---	UMC513	P	---	WEDNESDAY	1	08:00:00	09:40:00	\N
5713	\N	3C3A	L106	UCS537	P	GS	WEDNESDAY	1	08:00:00	09:40:00	\N
5714	\N	3C3A	L207	UCS542	P	GUK-RA	WEDNESDAY	1	08:00:00	09:40:00	\N
5715	\N	3C3A	LP108	UCS551	P	JS	WEDNESDAY	1	08:00:00	09:40:00	\N
5716	\N	3C3C	L408	UCS531	P	ISN-RA	WEDNESDAY	1	08:00:00	09:40:00	\N
5717	\N	3C3C	L002	UCS532	P	ST	WEDNESDAY	1	08:00:00	09:40:00	\N
5718	\N	3C3C	L003	UCS548	P	SAK-CRA	WEDNESDAY	1	08:00:00	09:40:00	\N
5719	\N	3C3C	---	UMC513	P	---	WEDNESDAY	1	08:00:00	09:40:00	\N
5720	\N	3C3C	L106	UCS537	P	GS	WEDNESDAY	1	08:00:00	09:40:00	\N
5721	\N	3C3C	L207	UCS542	P	GUK-RA	WEDNESDAY	1	08:00:00	09:40:00	\N
5722	\N	3C3C	LP108	UCS551	P	JS	WEDNESDAY	1	08:00:00	09:40:00	\N
5723	\N	3C4A	L002	UCS532	P	ST	WEDNESDAY	1	08:00:00	09:40:00	\N
5724	\N	3C4A	---	UMC513	P	---	WEDNESDAY	1	08:00:00	09:40:00	\N
5725	\N	3C4A	L106	UCS537	P	GS	WEDNESDAY	1	08:00:00	09:40:00	\N
5726	\N	3C4A	L207	UCS542	P	GUK-RA	WEDNESDAY	1	08:00:00	09:40:00	\N
5727	\N	3C81A	L106	UCS537	P	GS	WEDNESDAY	1	08:00:00	09:40:00	First Week
5728	\N	3C81A	L206	UCS537	P	MKB	WEDNESDAY	1	08:00:00	09:40:00	Second Week
5729	3Q1	\N	LT101	UCS002	L	LT101	WEDNESDAY	6	12:10:00	13:00:00	\N
5730	3Q1	\N	LT102	UTD004	L	LT101	WEDNESDAY	6	12:10:00	13:00:00	\N
5731	3Q1	\N	B303	UHU016	L	LT101	WEDNESDAY	6	12:10:00	13:00:00	\N
5732	3Q1	\N	F201	UMA069	L	LT101	WEDNESDAY	6	12:10:00	13:00:00	\N
5733	3Q1	\N	LT101	UCS002	L	LT101	THURSDAY	1	08:00:00	08:50:00	\N
5734	3Q1	\N	LT102	UTD004	L	LT101	THURSDAY	1	08:00:00	08:50:00	\N
5735	3Q1	\N	B303	UHU016	L	LT101	THURSDAY	1	08:00:00	08:50:00	\N
5736	3Q1	\N	F201	UMA069	L	LT101	THURSDAY	1	08:00:00	08:50:00	\N
5737	3C1	\N	LT102	UML501	L	LT301	THURSDAY	4	10:30:00	11:20:00	First Week
5738	3C1	\N	LT102	UML501	L	LT401	THURSDAY	4	10:30:00	11:20:00	Second Week
5739	3C1	\N	LT102	UML501	L	LP109	THURSDAY	4	10:30:00	11:20:00	Week 3
5740	3C1	\N	LT102	UML501	L	LP108	THURSDAY	4	10:30:00	11:20:00	Week 4
5741	3C1	\N	LT102	UML501	L	E101	THURSDAY	4	10:30:00	11:20:00	Week 5
5742	3C1	\N	LT102	UML501	L	LT101	THURSDAY	4	10:30:00	11:20:00	Week 7
5743	3C1	\N	LT102	UML501	L	LT102	THURSDAY	4	10:30:00	11:20:00	Week 8
5744	3C1	\N	LT102	UML501	L	E104	THURSDAY	4	10:30:00	11:20:00	Week 9
5745	3C1	\N	LT102	UML501	L	T106	THURSDAY	4	10:30:00	11:20:00	Week 10
5746	3C2	\N	LT402	UCS553	L	LT301	THURSDAY	4	10:30:00	11:20:00	First Week
5747	3C2	\N	LT402	UCS553	L	LT401	THURSDAY	4	10:30:00	11:20:00	Second Week
5748	3C2	\N	LT402	UCS553	L	LP109	THURSDAY	4	10:30:00	11:20:00	Week 3
5824	3C1	\N	LT101	UCS551	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5749	3C2	\N	LT402	UCS553	L	LP108	THURSDAY	4	10:30:00	11:20:00	Week 4
5750	3C2	\N	LT402	UCS553	L	E101	THURSDAY	4	10:30:00	11:20:00	Week 5
5751	3C2	\N	LT402	UCS553	L	LT101	THURSDAY	4	10:30:00	11:20:00	Week 7
5752	3C2	\N	LT402	UCS553	L	LT102	THURSDAY	4	10:30:00	11:20:00	Week 8
5753	3C2	\N	LT402	UCS553	L	E104	THURSDAY	4	10:30:00	11:20:00	Week 9
5754	3C2	\N	LT402	UCS553	L	T106	THURSDAY	4	10:30:00	11:20:00	Week 10
5755	3C4	\N	LT303	UCS510	L	LT301	THURSDAY	4	10:30:00	11:20:00	First Week
5756	3C4	\N	LT303	UCS510	L	LT402	THURSDAY	4	10:30:00	11:20:00	Second Week
5757	3C4	\N	LT303	UCS510	L	LP109	THURSDAY	4	10:30:00	11:20:00	Week 3
5758	3C4	\N	LT303	UCS510	L	LP108	THURSDAY	4	10:30:00	11:20:00	Week 4
5759	3C4	\N	LT303	UCS510	L	E101	THURSDAY	4	10:30:00	11:20:00	Week 5
5760	3C4	\N	LT303	UCS510	L	LT101	THURSDAY	4	10:30:00	11:20:00	Week 7
5761	3C4	\N	LT303	UCS510	L	LT102	THURSDAY	4	10:30:00	11:20:00	Week 8
5762	3C4	\N	LT303	UCS510	L	E104	THURSDAY	4	10:30:00	11:20:00	Week 9
5763	3C4	\N	LT303	UCS510	L	T106	THURSDAY	4	10:30:00	11:20:00	Week 10
5764	3C5	\N	LT302	UCS510	L	LT302	THURSDAY	4	10:30:00	11:20:00	First Week
5765	3C5	\N	LT302	UCS510	L	LT402	THURSDAY	4	10:30:00	11:20:00	Second Week
5766	3C5	\N	LT302	UCS510	L	LP109	THURSDAY	4	10:30:00	11:20:00	Week 3
5767	3C5	\N	LT302	UCS510	L	LP108	THURSDAY	4	10:30:00	11:20:00	Week 4
5768	3C5	\N	LT302	UCS510	L	E101	THURSDAY	4	10:30:00	11:20:00	Week 5
5769	3C5	\N	LT302	UCS510	L	LT101	THURSDAY	4	10:30:00	11:20:00	Week 7
5770	3C5	\N	LT302	UCS510	L	LT102	THURSDAY	4	10:30:00	11:20:00	Week 8
5771	3C5	\N	LT302	UCS510	L	E104	THURSDAY	4	10:30:00	11:20:00	Week 9
5772	3C5	\N	LT302	UCS510	L	T106	THURSDAY	4	10:30:00	11:20:00	Week 10
5773	3C7	\N	T106	UCS615	L	LT302	THURSDAY	4	10:30:00	11:20:00	First Week
5774	3C7	\N	T106	UCS615	L	LT402	THURSDAY	4	10:30:00	11:20:00	Second Week
5775	3C7	\N	T106	UCS615	L	LP109	THURSDAY	4	10:30:00	11:20:00	Week 3
5776	3C7	\N	T106	UCS615	L	LP108	THURSDAY	4	10:30:00	11:20:00	Week 4
5777	3C7	\N	T106	UCS615	L	E101	THURSDAY	4	10:30:00	11:20:00	Week 5
5778	3C7	\N	T106	UCS615	L	LT101	THURSDAY	4	10:30:00	11:20:00	Week 7
5779	3C7	\N	T106	UCS615	L	LT102	THURSDAY	4	10:30:00	11:20:00	Week 8
5780	3C7	\N	T106	UCS615	L	E104	THURSDAY	4	10:30:00	11:20:00	Week 9
5781	3C7	\N	T106	UCS615	L	T106	THURSDAY	4	10:30:00	11:20:00	Week 10
5782	3C7	\N	LT102	UML501	L	LT302	THURSDAY	4	10:30:00	11:20:00	First Week
5783	3C7	\N	LT102	UML501	L	LT402	THURSDAY	4	10:30:00	11:20:00	Second Week
5784	3C7	\N	LT102	UML501	L	LP109	THURSDAY	4	10:30:00	11:20:00	Week 3
5785	3C7	\N	LT102	UML501	L	LP108	THURSDAY	4	10:30:00	11:20:00	Week 4
5786	3C7	\N	LT102	UML501	L	E101	THURSDAY	4	10:30:00	11:20:00	Week 5
5787	3C7	\N	LT102	UML501	L	LT101	THURSDAY	4	10:30:00	11:20:00	Week 7
5788	3C7	\N	LT102	UML501	L	LT102	THURSDAY	4	10:30:00	11:20:00	Week 8
5789	3C7	\N	LT102	UML501	L	E104	THURSDAY	4	10:30:00	11:20:00	Week 9
5790	3C7	\N	LT102	UML501	L	T106	THURSDAY	4	10:30:00	11:20:00	Week 10
5791	3Q1	\N	LT401	UML501	L	LT303	THURSDAY	4	10:30:00	11:20:00	First Week
5792	3Q1	\N	LT401	UML501	L	LT403	THURSDAY	4	10:30:00	11:20:00	Second Week
5793	3Q1	\N	LT401	UML501	L	LP109	THURSDAY	4	10:30:00	11:20:00	Week 3
5794	3Q1	\N	LT401	UML501	L	LP108	THURSDAY	4	10:30:00	11:20:00	Week 4
5795	3Q1	\N	LT401	UML501	L	E101	THURSDAY	4	10:30:00	11:20:00	Week 5
5796	3Q1	\N	LT401	UML501	L	LT101	THURSDAY	4	10:30:00	11:20:00	Week 7
5797	3Q1	\N	LT401	UML501	L	LT102	THURSDAY	4	10:30:00	11:20:00	Week 8
5798	3Q1	\N	LT401	UML501	L	E104	THURSDAY	4	10:30:00	11:20:00	Week 9
5799	3Q1	\N	LT401	UML501	L	T106	THURSDAY	4	10:30:00	11:20:00	Week 10
5800	3Q2	\N	LT403	UCS553	L	LT303	THURSDAY	4	10:30:00	11:20:00	First Week
5801	3Q2	\N	LT403	UCS553	L	LT403	THURSDAY	4	10:30:00	11:20:00	Second Week
5802	3Q2	\N	LT403	UCS553	L	LP109	THURSDAY	4	10:30:00	11:20:00	Week 3
5803	3Q2	\N	LT403	UCS553	L	LP108	THURSDAY	4	10:30:00	11:20:00	Week 4
5804	3Q2	\N	LT403	UCS553	L	E101	THURSDAY	4	10:30:00	11:20:00	Week 5
5805	3Q2	\N	LT403	UCS553	L	LT101	THURSDAY	4	10:30:00	11:20:00	Week 7
5806	3Q2	\N	LT403	UCS553	L	LT102	THURSDAY	4	10:30:00	11:20:00	Week 8
5807	3Q2	\N	LT403	UCS553	L	E104	THURSDAY	4	10:30:00	11:20:00	Week 9
5808	3Q2	\N	LT403	UCS553	L	T106	THURSDAY	4	10:30:00	11:20:00	Week 10
5809	3P1	\N	LT301	UCS421	L	LT303	THURSDAY	4	10:30:00	11:20:00	First Week
5810	3P1	\N	LT301	UCS421	L	LT403	THURSDAY	4	10:30:00	11:20:00	Second Week
5811	3P1	\N	LT301	UCS421	L	LP109	THURSDAY	4	10:30:00	11:20:00	Week 3
5812	3P1	\N	LT301	UCS421	L	LP108	THURSDAY	4	10:30:00	11:20:00	Week 4
5813	3P1	\N	LT301	UCS421	L	E101	THURSDAY	4	10:30:00	11:20:00	Week 5
5814	3P1	\N	LT301	UCS421	L	LT101	THURSDAY	4	10:30:00	11:20:00	Week 7
5815	3P1	\N	LT301	UCS421	L	LT102	THURSDAY	4	10:30:00	11:20:00	Week 8
5816	3P1	\N	LT301	UCS421	L	E104	THURSDAY	4	10:30:00	11:20:00	Week 9
5817	3P1	\N	LT301	UCS421	L	T106	THURSDAY	4	10:30:00	11:20:00	Week 10
5818	3C1	\N	LT301	UCS531	L	LT301	THURSDAY	5	11:20:00	12:10:00	\N
5819	3C1	\N	LT401	UCS548	L	LT401	THURSDAY	5	11:20:00	12:10:00	\N
5820	3C1	\N	LP109	UCS532	L	LP109	THURSDAY	5	11:20:00	12:10:00	\N
5821	3C1	\N	LP108	UCS534	L	LP108	THURSDAY	5	11:20:00	12:10:00	\N
5822	3C1	\N	E101	UCS537	L	E101	THURSDAY	5	11:20:00	12:10:00	\N
5823	3C1	\N	LT101	UCS542	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5825	3C1	\N	LT102	UCS668	L	LT102	THURSDAY	5	11:20:00	12:10:00	\N
5826	3C1	\N	E104	UCS550	L	E104	THURSDAY	5	11:20:00	12:10:00	\N
5827	3C1	\N	T106	UMC513	L	T106	THURSDAY	5	11:20:00	12:10:00	\N
5828	3C2	\N	LT301	UCS531	L	LT301	THURSDAY	5	11:20:00	12:10:00	\N
5829	3C2	\N	LT401	UCS548	L	LT401	THURSDAY	5	11:20:00	12:10:00	\N
5830	3C2	\N	LP109	UCS532	L	LP109	THURSDAY	5	11:20:00	12:10:00	\N
5831	3C2	\N	LP108	UCS534	L	LP108	THURSDAY	5	11:20:00	12:10:00	\N
5832	3C2	\N	E101	UCS537	L	E101	THURSDAY	5	11:20:00	12:10:00	\N
5833	3C2	\N	LT101	UCS542	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5834	3C2	\N	LT101	UCS551	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5835	3C2	\N	LT102	UCS668	L	LT102	THURSDAY	5	11:20:00	12:10:00	\N
5836	3C2	\N	E104	UCS550	L	E104	THURSDAY	5	11:20:00	12:10:00	\N
5837	3C2	\N	T106	UMC513	L	T106	THURSDAY	5	11:20:00	12:10:00	\N
5838	3C3	\N	LT301	UCS531	L	LT301	THURSDAY	5	11:20:00	12:10:00	\N
5839	3C3	\N	LT401	UCS548	L	LT401	THURSDAY	5	11:20:00	12:10:00	\N
5840	3C3	\N	LP109	UCS532	L	LP109	THURSDAY	5	11:20:00	12:10:00	\N
5841	3C3	\N	LP108	UCS534	L	LP108	THURSDAY	5	11:20:00	12:10:00	\N
5842	3C3	\N	E101	UCS537	L	E101	THURSDAY	5	11:20:00	12:10:00	\N
5843	3C3	\N	LT101	UCS542	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5844	3C3	\N	LT101	UCS551	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5845	3C3	\N	LT102	UCS668	L	LT102	THURSDAY	5	11:20:00	12:10:00	\N
5846	3C3	\N	E104	UCS550	L	E104	THURSDAY	5	11:20:00	12:10:00	\N
5847	3C3	\N	T106	UMC513	L	T106	THURSDAY	5	11:20:00	12:10:00	\N
5848	3C4	\N	LT301	UCS531	L	LT301	THURSDAY	5	11:20:00	12:10:00	\N
5849	3C4	\N	LT402	UCS548	L	LT402	THURSDAY	5	11:20:00	12:10:00	\N
5850	3C4	\N	LP109	UCS532	L	LP109	THURSDAY	5	11:20:00	12:10:00	\N
5851	3C4	\N	LP108	UCS534	L	LP108	THURSDAY	5	11:20:00	12:10:00	\N
5852	3C4	\N	E101	UCS537	L	E101	THURSDAY	5	11:20:00	12:10:00	\N
5853	3C4	\N	LT101	UCS542	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5854	3C4	\N	LT101	UCS551	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5855	3C4	\N	LT102	UCS668	L	LT102	THURSDAY	5	11:20:00	12:10:00	\N
5856	3C4	\N	E104	UCS550	L	E104	THURSDAY	5	11:20:00	12:10:00	\N
5857	3C4	\N	T106	UMC513	L	T106	THURSDAY	5	11:20:00	12:10:00	\N
5858	3C5	\N	LT302	UCS531	L	LT302	THURSDAY	5	11:20:00	12:10:00	\N
5859	3C5	\N	LT402	UCS548	L	LT402	THURSDAY	5	11:20:00	12:10:00	\N
5860	3C5	\N	LP109	UCS532	L	LP109	THURSDAY	5	11:20:00	12:10:00	\N
5861	3C5	\N	LP108	UCS534	L	LP108	THURSDAY	5	11:20:00	12:10:00	\N
5862	3C5	\N	E101	UCS537	L	E101	THURSDAY	5	11:20:00	12:10:00	\N
5863	3C5	\N	LT101	UCS542	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5864	3C5	\N	LT101	UCS551	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5865	3C5	\N	LT102	UCS668	L	LT102	THURSDAY	5	11:20:00	12:10:00	\N
5866	3C5	\N	E104	UCS550	L	E104	THURSDAY	5	11:20:00	12:10:00	\N
5867	3C5	\N	T106	UMC513	L	T106	THURSDAY	5	11:20:00	12:10:00	\N
5868	3C6	\N	LT302	UCS531	L	LT302	THURSDAY	5	11:20:00	12:10:00	\N
5869	3C6	\N	LT402	UCS548	L	LT402	THURSDAY	5	11:20:00	12:10:00	\N
5870	3C6	\N	LP109	UCS532	L	LP109	THURSDAY	5	11:20:00	12:10:00	\N
5871	3C6	\N	LP108	UCS534	L	LP108	THURSDAY	5	11:20:00	12:10:00	\N
5872	3C6	\N	E101	UCS537	L	E101	THURSDAY	5	11:20:00	12:10:00	\N
5873	3C6	\N	LT101	UCS542	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5874	3C6	\N	LT101	UCS551	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5875	3C6	\N	LT102	UCS668	L	LT102	THURSDAY	5	11:20:00	12:10:00	\N
5876	3C6	\N	E104	UCS550	L	E104	THURSDAY	5	11:20:00	12:10:00	\N
5877	3C6	\N	T106	UMC513	L	T106	THURSDAY	5	11:20:00	12:10:00	\N
5878	3C7	\N	LT302	UCS531	L	LT302	THURSDAY	5	11:20:00	12:10:00	\N
5879	3C7	\N	LT402	UCS548	L	LT402	THURSDAY	5	11:20:00	12:10:00	\N
5880	3C7	\N	LP109	UCS532	L	LP109	THURSDAY	5	11:20:00	12:10:00	\N
5881	3C7	\N	LP108	UCS534	L	LP108	THURSDAY	5	11:20:00	12:10:00	\N
5882	3C7	\N	E101	UCS537	L	E101	THURSDAY	5	11:20:00	12:10:00	\N
5883	3C7	\N	LT101	UCS542	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5884	3C7	\N	LT101	UCS551	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5885	3C7	\N	LT102	UCS668	L	LT102	THURSDAY	5	11:20:00	12:10:00	\N
5886	3C7	\N	E104	UCS550	L	E104	THURSDAY	5	11:20:00	12:10:00	\N
5887	3C7	\N	T106	UMC513	L	T106	THURSDAY	5	11:20:00	12:10:00	\N
5888	3Q1	\N	LT303	UCS531	L	LT303	THURSDAY	5	11:20:00	12:10:00	\N
5889	3Q1	\N	LT403	UCS548	L	LT403	THURSDAY	5	11:20:00	12:10:00	\N
5890	3Q1	\N	LP109	UCS532	L	LP109	THURSDAY	5	11:20:00	12:10:00	\N
5891	3Q1	\N	LP108	UCS534	L	LP108	THURSDAY	5	11:20:00	12:10:00	\N
5892	3Q1	\N	E101	UCS537	L	E101	THURSDAY	5	11:20:00	12:10:00	\N
5893	3Q1	\N	LT101	UCS542	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5894	3Q1	\N	LT101	UCS551	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5895	3Q1	\N	LT102	UCS668	L	LT102	THURSDAY	5	11:20:00	12:10:00	\N
5896	3Q1	\N	E104	UCS550	L	E104	THURSDAY	5	11:20:00	12:10:00	\N
5897	3Q1	\N	T106	UMC513	L	T106	THURSDAY	5	11:20:00	12:10:00	\N
5898	3Q2	\N	LT303	UCS531	L	LT303	THURSDAY	5	11:20:00	12:10:00	\N
5899	3Q2	\N	LT403	UCS548	L	LT403	THURSDAY	5	11:20:00	12:10:00	\N
5900	3Q2	\N	LP109	UCS532	L	LP109	THURSDAY	5	11:20:00	12:10:00	\N
5901	3Q2	\N	LP108	UCS534	L	LP108	THURSDAY	5	11:20:00	12:10:00	\N
5902	3Q2	\N	E101	UCS537	L	E101	THURSDAY	5	11:20:00	12:10:00	\N
5903	3Q2	\N	LT101	UCS542	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5904	3Q2	\N	LT101	UCS551	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5905	3Q2	\N	LT102	UCS668	L	LT102	THURSDAY	5	11:20:00	12:10:00	\N
5906	3Q2	\N	E104	UCS550	L	E104	THURSDAY	5	11:20:00	12:10:00	\N
5907	3Q2	\N	T106	UMC513	L	T106	THURSDAY	5	11:20:00	12:10:00	\N
5908	3Q3	\N	LT303	UCS531	L	LT303	THURSDAY	5	11:20:00	12:10:00	\N
5909	3Q3	\N	LT403	UCS548	L	LT403	THURSDAY	5	11:20:00	12:10:00	\N
5910	3Q3	\N	LP109	UCS532	L	LP109	THURSDAY	5	11:20:00	12:10:00	\N
5911	3Q3	\N	LP108	UCS534	L	LP108	THURSDAY	5	11:20:00	12:10:00	\N
5912	3Q3	\N	E101	UCS537	L	E101	THURSDAY	5	11:20:00	12:10:00	\N
5913	3Q3	\N	LT101	UCS542	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5914	3Q3	\N	LT101	UCS551	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5915	3Q3	\N	LT102	UCS668	L	LT102	THURSDAY	5	11:20:00	12:10:00	\N
5916	3Q3	\N	E104	UCS550	L	E104	THURSDAY	5	11:20:00	12:10:00	\N
5917	3Q3	\N	T106	UMC513	L	T106	THURSDAY	5	11:20:00	12:10:00	\N
5918	3P1	\N	LT303	UCS531	L	LT303	THURSDAY	5	11:20:00	12:10:00	\N
5919	3P1	\N	LT403	UCS548	L	LT403	THURSDAY	5	11:20:00	12:10:00	\N
5920	3P1	\N	LP109	UCS532	L	LP109	THURSDAY	5	11:20:00	12:10:00	\N
5921	3P1	\N	LP108	UCS534	L	LP108	THURSDAY	5	11:20:00	12:10:00	\N
5922	3P1	\N	E101	UCS537	L	E101	THURSDAY	5	11:20:00	12:10:00	\N
5923	3P1	\N	LT101	UCS542	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5924	3P1	\N	LT101	UCS551	L	LT101	THURSDAY	5	11:20:00	12:10:00	\N
5925	3P1	\N	LT102	UCS668	L	LT102	THURSDAY	5	11:20:00	12:10:00	\N
5926	3P1	\N	E104	UCS550	L	E104	THURSDAY	5	11:20:00	12:10:00	\N
5927	3P1	\N	T106	UMC513	L	T106	THURSDAY	5	11:20:00	12:10:00	\N
5928	3X1	\N	LP109	UCS532	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
5929	3X1	\N	LP108	UCS534	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
5930	3X1	\N	E101	UCS537	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
5931	3X1	\N	LT101	UCS542	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
5932	3X1	\N	LT101	UCS551	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
5933	3X1	\N	LT102	UCS668	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
5934	3X1	\N	E104	UCS550	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
5935	3X1	\N	T106	UMC513	L	\N	THURSDAY	5	11:20:00	12:10:00	\N
5936	3C1	\N	LT401	UCS548	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5937	3C1	\N	LP109	UCS532	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5938	3C1	\N	LP108	UCS534	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5939	3C1	\N	E101	UCS537	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5940	3C1	\N	LT101	UCS542	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5941	3C1	\N	LT101	UCS551	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5942	3C1	\N	LT102	UCS668	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5943	3C1	\N	E104	UCS550	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5944	3C1	\N	T106	UMC513	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5945	3C2	\N	LT401	UCS548	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5946	3C2	\N	LP109	UCS532	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5947	3C2	\N	LP108	UCS534	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5948	3C2	\N	E101	UCS537	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5949	3C2	\N	LT101	UCS542	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5950	3C2	\N	LT101	UCS551	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5951	3C2	\N	LT102	UCS668	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5952	3C2	\N	E104	UCS550	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5953	3C2	\N	T106	UMC513	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5954	3C3	\N	LT401	UCS548	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5955	3C3	\N	LP109	UCS532	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5956	3C3	\N	LP108	UCS534	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5957	3C3	\N	E101	UCS537	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5958	3C3	\N	LT101	UCS542	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5959	3C3	\N	LT101	UCS551	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5960	3C3	\N	LT102	UCS668	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5961	3C3	\N	E104	UCS550	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5962	3C3	\N	T106	UMC513	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5963	3C4	\N	LT402	UCS548	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5964	3C4	\N	LP109	UCS532	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5965	3C4	\N	LP108	UCS534	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5966	3C4	\N	E101	UCS537	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5967	3C4	\N	LT101	UCS542	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5968	3C4	\N	LT101	UCS551	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5969	3C4	\N	LT102	UCS668	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5970	3C4	\N	E104	UCS550	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5971	3C4	\N	T106	UMC513	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5972	3C5	\N	LT402	UCS548	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5973	3C5	\N	LP109	UCS532	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5974	3C5	\N	LP108	UCS534	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5975	3C5	\N	E101	UCS537	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5976	3C5	\N	LT101	UCS542	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5977	3C5	\N	LT101	UCS551	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5978	3C5	\N	LT102	UCS668	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5979	3C5	\N	E104	UCS550	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5980	3C5	\N	T106	UMC513	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5981	3C6	\N	LT402	UCS548	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5982	3C6	\N	LP109	UCS532	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5983	3C6	\N	LP108	UCS534	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5984	3C6	\N	E101	UCS537	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5985	3C6	\N	LT101	UCS542	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5986	3C6	\N	LT101	UCS551	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5987	3C6	\N	LT102	UCS668	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5988	3C6	\N	E104	UCS550	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5989	3C6	\N	T106	UMC513	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5991	3C7	\N	LP109	UCS532	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5992	3C7	\N	LP108	UCS534	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5993	3C7	\N	E101	UCS537	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5994	3C7	\N	LT101	UCS542	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5990	3C7	\N	LT402	UCS548	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5995	3C7	\N	LT101	UCS551	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5996	3C7	\N	LT102	UCS668	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5997	3C7	\N	E104	UCS550	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5998	3C7	\N	T106	UMC513	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
5999	3Q1	\N	LT403	UCS548	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6000	3Q1	\N	LP109	UCS532	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6001	3Q1	\N	LP108	UCS534	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6002	3Q1	\N	E101	UCS537	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6003	3Q1	\N	LT101	UCS542	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6004	3Q1	\N	LT101	UCS551	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6005	3Q1	\N	LT102	UCS668	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6006	3Q1	\N	E104	UCS550	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6007	3Q1	\N	T106	UMC513	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6008	3Q2	\N	LT403	UCS548	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6009	3Q2	\N	LP109	UCS532	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6010	3Q2	\N	LP108	UCS534	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6011	3Q2	\N	E101	UCS537	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6012	3Q2	\N	LT101	UCS542	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6013	3Q2	\N	LT101	UCS551	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6014	3Q2	\N	LT102	UCS668	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6015	3Q2	\N	E104	UCS550	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6016	3Q2	\N	T106	UMC513	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6017	3Q3	\N	LT403	UCS548	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6018	3Q3	\N	LP109	UCS532	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6019	3Q3	\N	LP108	UCS534	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6020	3Q3	\N	E101	UCS537	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6021	3Q3	\N	LT101	UCS542	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6022	3Q3	\N	LT101	UCS551	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6023	3Q3	\N	LT102	UCS668	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6024	3Q3	\N	E104	UCS550	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6025	3Q3	\N	T106	UMC513	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6026	3P1	\N	LT403	UCS548	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6027	3P1	\N	LP109	UCS532	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6028	3P1	\N	LP108	UCS534	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6029	3P1	\N	E101	UCS537	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6030	3P1	\N	LT101	UCS542	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6031	3P1	\N	LT101	UCS551	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6032	3P1	\N	LT102	UCS668	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6033	3P1	\N	E104	UCS550	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6034	3P1	\N	T106	UMC513	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6035	\N	3C4A	L302	UCS531	P	VPS	FRIDAY	8	13:50:00	15:30:00	\N
6036	\N	3C4A	L307	UCS548	P	\N	FRIDAY	8	13:50:00	15:30:00	\N
6037	\N	3C4A	L409	UCS534	P	MAN	FRIDAY	8	13:50:00	15:30:00	\N
6038	\N	3C4A	LP108	UCS551	P	JS	FRIDAY	8	13:50:00	15:30:00	\N
6039	\N	3C4C	L302	UCS531	P	VPS	FRIDAY	8	13:50:00	15:30:00	\N
6040	\N	3C4C	L308	UCS548	P	DET	FRIDAY	8	13:50:00	15:30:00	\N
6041	\N	3C4C	L409	UCS534	P	MAN	FRIDAY	8	13:50:00	15:30:00	\N
6042	\N	3C4C	LP108	UCS551	P	JS	FRIDAY	8	13:50:00	15:30:00	\N
6043	\N	3C5A	L207	UMC513	P	\N	FRIDAY	8	13:50:00	15:30:00	\N
6044	\N	3C5A	L409	UCS534	P	MAN	FRIDAY	8	13:50:00	15:30:00	\N
6045	\N	3C5A	LP108	UCS551	P	JS	FRIDAY	8	13:50:00	15:30:00	\N
6046	\N	3C5A	L206	UCS542	P	MKB	FRIDAY	8	13:50:00	15:30:00	\N
6047	\N	3C6A	L401	UCS531	P	ANS	FRIDAY	8	13:50:00	15:30:00	\N
6048	\N	3C6A	L009	UCS548	P	SEM-CRA	FRIDAY	8	13:50:00	15:30:00	\N
6049	\N	3C6A	L207	UMC513	P	---	FRIDAY	8	13:50:00	15:30:00	\N
6050	\N	3C6A	L409	UCS534	P	MAN	FRIDAY	8	13:50:00	15:30:00	\N
6051	\N	3C6A	LP108	UCS551	P	JS	FRIDAY	8	13:50:00	15:30:00	\N
6052	\N	3C6A	L206	UCS542	P	MKB	FRIDAY	8	13:50:00	15:30:00	\N
6053	\N	3C6D	L202	UCS531	P	SAM	FRIDAY	8	13:50:00	15:30:00	\N
6054	\N	3C6D	L009	UCS548	P	SEM-CRA	FRIDAY	8	13:50:00	15:30:00	\N
6055	\N	3C6D	L207	UMC513	P	---	FRIDAY	8	13:50:00	15:30:00	\N
6056	\N	3C6D	L409	UCS534	P	MAN	FRIDAY	8	13:50:00	15:30:00	\N
6057	\N	3C6D	LP108	UCS551	P	JS	FRIDAY	8	13:50:00	15:30:00	\N
6058	\N	3C6D	L206	UCS542	P	MKB	FRIDAY	8	13:50:00	15:30:00	\N
6059	\N	3C7A	L402	UCS531	P	ISN-RA	FRIDAY	8	13:50:00	15:30:00	\N
6060	\N	3C7A	L313	UCS548	P	ANT-CRA	FRIDAY	8	13:50:00	15:30:00	\N
6061	\N	3C7A	L207	UMC513	P	---	FRIDAY	8	13:50:00	15:30:00	\N
6062	\N	3C7A	L409	UCS534	P	MAN	FRIDAY	8	13:50:00	15:30:00	\N
6063	\N	3C7A	LP108	UCS551	P	JS	FRIDAY	8	13:50:00	15:30:00	\N
6064	\N	3C7A	L206	UCS542	P	MKB	FRIDAY	8	13:50:00	15:30:00	\N
6065	\N	3C7C	L402	UCS531	P	ISN-RA	FRIDAY	8	13:50:00	15:30:00	\N
6066	\N	3C7C	L312	UCS548	P	SAK-CRA	FRIDAY	8	13:50:00	15:30:00	\N
6067	\N	3C7C	L207	UMC513	P	---	FRIDAY	8	13:50:00	15:30:00	\N
6068	\N	3C7C	L409	UCS534	P	MAN	FRIDAY	8	13:50:00	15:30:00	\N
6069	\N	3C7C	LP108	UCS551	P	JS	FRIDAY	8	13:50:00	15:30:00	\N
6070	\N	3C7C	L206	UCS542	P	MKB	FRIDAY	8	13:50:00	15:30:00	\N
6071	\N	3C81A	L302	UCS531	P	VPS	FRIDAY	8	13:50:00	15:30:00	\N
6072	\N	3C81A	L308	UCS548	P	DET	FRIDAY	8	13:50:00	15:30:00	\N
6073	\N	3C81A	L207	UMC513	P	---	FRIDAY	8	13:50:00	15:30:00	\N
6074	\N	3C81A	L409	UCS534	P	MAN	FRIDAY	8	13:50:00	15:30:00	\N
6075	\N	3C81A	LP108	UCS551	P	JS	FRIDAY	8	13:50:00	15:30:00	\N
6076	\N	4I1A	B302	URA731	P	DMG	MONDAY	1	08:00:00	09:40:00	First Week
6077	\N	4I1A	BAJAJ LAB	URA731	P	PKW	MONDAY	1	08:00:00	09:40:00	Second Week
6078	\N	4W1A	B302	URA731	P	DMG	MONDAY	1	08:00:00	09:40:00	First Week
6079	\N	4W1A	BAJAJ LAB	URA731	P	PKW	MONDAY	1	08:00:00	09:40:00	Second Week
6080	4D1	\N	E107	UMA601	L	E107	MONDAY	3	09:40:00	10:30:00	First Week
6081	4D1	\N	E107	UMA601	L	E313	MONDAY	3	09:40:00	10:30:00	Second Week
6082	4H1	\N	F207	URA753	L	F206	MONDAY	3	09:40:00	10:30:00	First Week
6083	4H1	\N	F207	URA753	L	F207	MONDAY	3	09:40:00	10:30:00	Second Week
6084	4H1	\N	F207	URA753	L	F109	MONDAY	3	09:40:00	10:30:00	Week 3
6085	4D1	\N	E313	UEE744	L	E107	MONDAY	4	10:30:00	11:20:00	Second Week
6086	4H1	\N	F206	UME742	L	F206	MONDAY	4	10:30:00	11:20:00	\N
6087	4H1	\N	F207	UME741	L	F207	MONDAY	4	10:30:00	11:20:00	\N
6088	4H1	\N	F109	UME744	L	F312	MONDAY	4	10:30:00	11:20:00	\N
6089	4I1	\N	LP108	URA745	L	F206	MONDAY	4	10:30:00	11:20:00	First Week
6090	4I1	\N	LP108	URA745	L	F207	MONDAY	4	10:30:00	11:20:00	Second Week
6091	4I1	\N	LP108	URA745	L	F312	MONDAY	4	10:30:00	11:20:00	Week 3
6092	4F2	\N	B209	UEC719	L	B106	MONDAY	4	10:30:00	11:20:00	First Week
6093	4F2	\N	B209	UEC719	L	C211	MONDAY	4	10:30:00	11:20:00	Second Week
6094	4H1	\N	F206	UCS760	L	F206	MONDAY	5	11:20:00	12:10:00	\N
6095	4H1	\N	F207	URA751	L	F207	MONDAY	5	11:20:00	12:10:00	\N
6096	4H1	\N	F312	UME751	L	F312	MONDAY	5	11:20:00	12:10:00	\N
6097	4I1	\N	F206	UCS760	L	F206	MONDAY	5	11:20:00	12:10:00	\N
6098	4I1	\N	F207	URA751	L	F207	MONDAY	5	11:20:00	12:10:00	\N
6099	4I1	\N	F312	UME751	L	F312	MONDAY	5	11:20:00	12:10:00	\N
6100	4G1	\N	F302	UBT832	L	F302	MONDAY	5	11:20:00	12:10:00	First Week
6101	4G1	\N	F302	UBT832	L	F309	MONDAY	5	11:20:00	12:10:00	Second Week
6102	\N	4F2A	B106	UEC752	P	MFD	MONDAY	5	11:20:00	13:00:00	First Week
6103	\N	4F2A	C211	UEC752	P	GTJ	MONDAY	5	11:20:00	13:00:00	Second Week
6104	4H1	\N	F207	URA751	L	\N	MONDAY	6	12:10:00	13:00:00	\N
6105	4H1	\N	F312	UME751	L	\N	MONDAY	6	12:10:00	13:00:00	\N
6106	4H1	\N	F102	UME754	L	\N	MONDAY	6	12:10:00	13:00:00	\N
6107	4H1	\N	F107	UME743	L	\N	MONDAY	6	12:10:00	13:00:00	\N
6108	4I1	\N	F207	URA751	L	\N	MONDAY	6	12:10:00	13:00:00	\N
6109	4I1	\N	F312	UME751	L	\N	MONDAY	6	12:10:00	13:00:00	\N
6110	4E1	\N	E107	UEI744	L	PDC(C220)	MONDAY	7	13:00:00	13:50:00	\N
6111	4E1	\N	E307	UEI743	L	PDC(C220)	MONDAY	7	13:00:00	13:50:00	\N
6112	4H1	\N	F206	UME752	L	B303	MONDAY	8	13:50:00	14:40:00	\N
6113	4H1	\N	F207	URA413	L	B303	MONDAY	8	13:50:00	14:40:00	\N
6114	4H1	\N	F110	URA741	L	B303	MONDAY	8	13:50:00	14:40:00	\N
6115	\N	4O1A	C202	UEC735	P	DVG	MONDAY	8	13:50:00	15:30:00	\N
6116	\N	4O1A	B106	UCS750	P	MFD	MONDAY	8	13:50:00	15:30:00	\N
6117	\N	4O1A	L102	UCS762	P	GS	MONDAY	8	13:50:00	15:30:00	\N
6118	\N	4O1A	L103	UCS760	P	RAH	MONDAY	8	13:50:00	15:30:00	\N
6119	\N	4F1A	C211	UEC630	P	GTJ	MONDAY	8	13:50:00	15:30:00	\N
6120	\N	4F1A	B106	UEC752	P	MFD	MONDAY	8	13:50:00	15:30:00	\N
6121	\N	4F1A	L102	UCS750	P	GS	MONDAY	8	13:50:00	15:30:00	\N
6122	\N	4F1A	L103	UCS762	P	RAH	MONDAY	8	13:50:00	15:30:00	\N
6123	\N	4F1A	L429	UCS760	P	HMK	MONDAY	8	13:50:00	15:30:00	\N
6124	4E1	\N	E107	UEI801	L	E107	MONDAY	10	15:30:00	16:20:00	First Week
6125	4E1	\N	E107	UEI801	L	E108	MONDAY	10	15:30:00	16:20:00	Second Week
6126	4H1	\N	F207	UME752	L	F207	TUESDAY	3	09:40:00	10:30:00	Second Week
6127	4I1	\N	F207	URA753	L	LP108	TUESDAY	4	10:30:00	11:20:00	First Week
6128	4I1	\N	F109	URA753	L	F111	TUESDAY	4	10:30:00	11:20:00	Second Week
6129	4H1	\N	F207	UME730	L	F207	TUESDAY	5	11:20:00	12:10:00	First Week
6130	4I1	\N	LP108	URA745	L	LP108	TUESDAY	5	11:20:00	12:10:00	First Week
6131	4I1	\N	F111	URA745	L	F111	TUESDAY	5	11:20:00	12:10:00	Second Week
6132	4O1	\N	B307	UEC735	L	B209	TUESDAY	5	11:20:00	12:10:00	\N
6133	4O1	\N	B209	UEC752	L	LP106	TUESDAY	5	11:20:00	12:10:00	\N
6134	4O1	\N	LP106	UCS751	L	E304	TUESDAY	5	11:20:00	12:10:00	\N
6135	4O1	\N	E304	UCS752	L	LP109	TUESDAY	5	11:20:00	12:10:00	\N
6136	4O1	\N	LP109	UCS754	L	T101	TUESDAY	5	11:20:00	12:10:00	\N
6137	4O1	\N	T101	UCS758	L	E305	TUESDAY	5	11:20:00	12:10:00	\N
6138	4O1	\N	E305	UCS750	L	E308	TUESDAY	5	11:20:00	12:10:00	\N
6139	4O1	\N	E308	UCS762	L	T102	TUESDAY	5	11:20:00	12:10:00	\N
6140	4O1	\N	T102	UCS760	L	E205	TUESDAY	5	11:20:00	12:10:00	\N
6141	4O1	\N	E205	UCS748	L	F105	TUESDAY	5	11:20:00	12:10:00	\N
6142	4O1	\N	F105	UCS745	L	E104	TUESDAY	5	11:20:00	12:10:00	\N
6143	4O1	\N	E104	UCS772	L	LT102	TUESDAY	5	11:20:00	12:10:00	\N
6144	4O1	\N	LT102	UMC743	L	B209	TUESDAY	5	11:20:00	12:10:00	\N
6145	4F1	\N	B209	UEC752	L	F208	TUESDAY	5	11:20:00	12:10:00	\N
6146	4F1	\N	LP106	UCS751	L	B209	TUESDAY	5	11:20:00	12:10:00	\N
6147	4F1	\N	E304	UCS752	L	LP106	TUESDAY	5	11:20:00	12:10:00	\N
6148	4F1	\N	LP109	UCS754	L	E304	TUESDAY	5	11:20:00	12:10:00	\N
6149	4F1	\N	T101	UCS758	L	LP109	TUESDAY	5	11:20:00	12:10:00	\N
6150	4F1	\N	E305	UCS750	L	T101	TUESDAY	5	11:20:00	12:10:00	\N
6151	4F1	\N	E308	UCS762	L	E305	TUESDAY	5	11:20:00	12:10:00	\N
6152	4F1	\N	T102	UCS760	L	E308	TUESDAY	5	11:20:00	12:10:00	\N
6153	4F1	\N	E205	UCS748	L	T102	TUESDAY	5	11:20:00	12:10:00	\N
6154	4F1	\N	F105	UCS745	L	E205	TUESDAY	5	11:20:00	12:10:00	\N
6155	4F1	\N	E104	UCS772	L	F105	TUESDAY	5	11:20:00	12:10:00	\N
6156	4F1	\N	LT102	UMC743	L	E104	TUESDAY	5	11:20:00	12:10:00	\N
6157	4O1	\N	LP106	UCS751	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6158	4O1	\N	E304	UCS752	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6159	4O1	\N	LP109	UCS754	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6160	4O1	\N	T101	UCS758	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6161	4O1	\N	E305	UCS750	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6162	4O1	\N	E308	UCS762	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6163	4O1	\N	T102	UCS760	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6164	4O1	\N	E205	UCS748	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6165	4O1	\N	F105	UCS745	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6166	4O1	\N	E104	UCS772	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6167	4O1	\N	LT102	UMC743	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6168	4F1	\N	B209	UEC752	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6169	4F1	\N	LP106	UCS751	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6170	4F1	\N	E304	UCS752	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6171	4F1	\N	LP109	UCS754	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6172	4F1	\N	T101	UCS758	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6173	4F1	\N	E305	UCS750	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6174	4F1	\N	E308	UCS762	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6175	4F1	\N	T102	UCS760	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6176	4F1	\N	E205	UCS748	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6177	4F1	\N	F105	UCS745	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6178	4F1	\N	E104	UCS772	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6179	4F1	\N	LT102	UMC743	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6180	4D1	\N	E107	ULC603	L	E107	TUESDAY	8	13:50:00	14:40:00	First Week
6181	4D1	\N	E107	ULC603	L	E108	TUESDAY	8	13:50:00	14:40:00	Second Week
6182	\N	4H1A	CSED	UCS760	P	CSED	TUESDAY	8	13:50:00	15:30:00	\N
6183	\N	4H1A	IA(H214)	URA751	P	NF	TUESDAY	8	13:50:00	15:30:00	\N
6184	\N	4H1A	MET	UME751	P	AMG	TUESDAY	8	13:50:00	15:30:00	\N
6185	\N	4H1A	MT(H104)	UME754	P	VKS	TUESDAY	8	13:50:00	15:30:00	\N
6186	\N	4H1A	CAM(H107)	UME743	P	RJS	TUESDAY	8	13:50:00	15:30:00	\N
6187	\N	4I1A	IA(H214)	URA751	P	NF	TUESDAY	8	13:50:00	15:30:00	First Week
6188	\N	4I1A	MET	URA751	P	AMG	TUESDAY	8	13:50:00	15:30:00	Second Week
6189	4E1	\N	E107	UEI801	L	E103	TUESDAY	10	15:30:00	16:20:00	First Week
6190	4E1	\N	E107	UEI801	L	E107	TUESDAY	10	15:30:00	16:20:00	Second Week
6191	4E1	\N	E107	UEI801	L	E108	TUESDAY	10	15:30:00	16:20:00	Week 3
6192	4S1	\N	B208	UCS646	L	B208	TUESDAY	10	15:30:00	16:20:00	First Week
6193	4S1	\N	B301	UCS646	L	B301	TUESDAY	10	15:30:00	16:20:00	Second Week
6194	\N	4I1A	PL2(L008)	UCS671	P	HMG	TUESDAY	10	15:30:00	17:10:00	First Week
6195	\N	4I1A	RT(H219A)	UCS671	P	SNK	TUESDAY	10	15:30:00	17:10:00	Second Week
6196	\N	4W1A	PL3(L010)	UCS671	P	ABP-RA	TUESDAY	10	15:30:00	17:10:00	First Week
6197	\N	4W1A	RT(H219A)	UCS671	P	SNK	TUESDAY	10	15:30:00	17:10:00	Second Week
6198	4E1	\N	E107	UEI735	L	\N	TUESDAY	11	16:20:00	17:10:00	\N
6199	4E1	\N	E108	UEI733	L	\N	TUESDAY	11	16:20:00	17:10:00	\N
6201	\N	4H1A	W	UCS668	P	RTK	WEDNESDAY	1	08:00:00	09:40:00	Second Week
6200	\N	4H1A	S	UCS668	P	CSED	WEDNESDAY	1	08:00:00	09:40:00	Week 3
6202	\N	4S1A	BMC(C323)	UCS646	P	SSH	WEDNESDAY	3	09:40:00	11:20:00	First Week
6203	\N	4S1A	ISD(C223)	UCS646	P	JPK	WEDNESDAY	3	09:40:00	11:20:00	Second Week
6204	\N	4D1A	PE(C113)	UEE744	P	SP	WEDNESDAY	4	10:30:00	12:10:00	\N
6205	4D1	\N	E107	UEE601	L	SJ	WEDNESDAY	4	10:30:00	11:20:00	\N
6206	\N	4D1A	PE(C113)	UEE744	P	SJ	WEDNESDAY	4	10:30:00	12:10:00	\N
6207	4H1	\N	F206	UME754	L	F109	WEDNESDAY	5	11:20:00	12:10:00	First Week
6208	4H1	\N	F207	UME754	L	F110	WEDNESDAY	5	11:20:00	12:10:00	Second Week
6209	4G1	\N	F302	UBT610	L	F302	WEDNESDAY	5	11:20:00	12:10:00	First Week
6210	4G1	\N	F302	UBT610	L	F208	WEDNESDAY	5	11:20:00	12:10:00	Second Week
6211	4E1	\N	LT101	UCS002	L	LT102	WEDNESDAY	6	12:10:00	13:00:00	\N
6212	4E1	\N	LP106	UHU018	L	LT102	WEDNESDAY	6	12:10:00	13:00:00	\N
6213	4E1	\N	B303	UHU016	L	LT102	WEDNESDAY	6	12:10:00	13:00:00	\N
6214	4E1	\N	F201	UMA069	L	LT102	WEDNESDAY	6	12:10:00	13:00:00	\N
6215	4D1	\N	LT101	UCS002	L	LT102	WEDNESDAY	6	12:10:00	13:00:00	\N
6216	4D1	\N	LP106	UHU018	L	LT102	WEDNESDAY	6	12:10:00	13:00:00	\N
6217	4D1	\N	B303	UHU016	L	LT102	WEDNESDAY	6	12:10:00	13:00:00	\N
6218	4D1	\N	F201	UMA069	L	LT102	WEDNESDAY	6	12:10:00	13:00:00	\N
6219	4O1	\N	LT101	UCS002	L	LT102	WEDNESDAY	6	12:10:00	13:00:00	\N
6220	4O1	\N	LP106	UHU018	L	LT102	WEDNESDAY	6	12:10:00	13:00:00	\N
6221	4O1	\N	B303	UHU016	L	LT102	WEDNESDAY	6	12:10:00	13:00:00	\N
6222	4O1	\N	F201	UMA069	L	LT102	WEDNESDAY	6	12:10:00	13:00:00	\N
6223	\N	4F1A	C211	UEC752	P	\N	WEDNESDAY	8	13:50:00	15:30:00	Second Week
6224	4E1	\N	E107	UEI801	L	E107	WEDNESDAY	10	15:30:00	16:20:00	First Week
6225	4E1	\N	E107	UEI801	L	E108	WEDNESDAY	10	15:30:00	16:20:00	Second Week
6226	4R1	\N	E106	UCT721	L	SEW	WEDNESDAY	10	15:30:00	16:20:00	First Week
6227	4R1	\N	PGAS-2(L410)	UCT721	L	NS	WEDNESDAY	10	15:30:00	16:20:00	Second Week
6228	4E1	\N	LT101	UCS002	L	LT102	THURSDAY	1	08:00:00	08:50:00	\N
6229	4E1	\N	LP106	UHU018	L	LT102	THURSDAY	1	08:00:00	08:50:00	\N
6230	4E1	\N	B303	UHU016	L	LT102	THURSDAY	1	08:00:00	08:50:00	\N
6231	4E1	\N	F201	UMA069	L	LT102	THURSDAY	1	08:00:00	08:50:00	\N
6232	4D1	\N	LT101	UCS002	L	LT102	THURSDAY	1	08:00:00	08:50:00	\N
6233	4D1	\N	LP106	UHU018	L	LT102	THURSDAY	1	08:00:00	08:50:00	\N
6234	4D1	\N	B303	UHU016	L	LT102	THURSDAY	1	08:00:00	08:50:00	\N
6235	4D1	\N	F201	UMA069	L	LT102	THURSDAY	1	08:00:00	08:50:00	\N
6236	4O1	\N	LT101	UCS002	L	LT102	THURSDAY	1	08:00:00	08:50:00	\N
6237	4O1	\N	LP106	UHU018	L	LT102	THURSDAY	1	08:00:00	08:50:00	\N
6238	4O1	\N	B303	UHU016	L	LT102	THURSDAY	1	08:00:00	08:50:00	\N
6239	4O1	\N	F201	UMA069	L	LT102	THURSDAY	1	08:00:00	08:50:00	\N
6240	4E1	\N	E107	UEI744	L	E107	THURSDAY	5	11:20:00	12:10:00	\N
6241	4E1	\N	E307	UEI743	L	E307	THURSDAY	5	11:20:00	12:10:00	\N
6242	4H1	\N	CSED ROOM	UCS668	L	CSED	THURSDAY	5	11:20:00	12:10:00	First Week
6243	4H1	\N	CSED ROOM	UCS668	L	B303	THURSDAY	5	11:20:00	12:10:00	Second Week
6325	\N	4Q1E	L102	UCS750	P	GS	MONDAY	8	13:50:00	15:30:00	\N
6244	4H1	\N	CSED ROOM	UCS668	L	F109	THURSDAY	5	11:20:00	12:10:00	Week 3
6245	4H1	\N	CSED ROOM	UCS668	L	F110	THURSDAY	5	11:20:00	12:10:00	Week 4
6246	4H1	\N	CSED ROOM	UCS668	L	F11	THURSDAY	5	11:20:00	12:10:00	Week 5
6247	4G1	\N	F302	UBT802	L	F302	THURSDAY	5	11:20:00	12:10:00	First Week
6248	4G1	\N	F302	UBT802	L	F208	THURSDAY	5	11:20:00	12:10:00	Second Week
6249	4V1	\N	F304	UEC634	L	F303	THURSDAY	5	11:20:00	12:10:00	Second Week
6250	4E1	\N	E307	UEI743	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6251	4H1	\N	B303	URA731	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6252	4H1	\N	F109	UME742	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6253	4H1	\N	F110	UME741	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6254	4H1	\N	F11	UME744	L	\N	THURSDAY	6	12:10:00	13:00:00	\N
6255	\N	4H1A	CSED	UCS760	P	CSED	THURSDAY	8	13:50:00	15:30:00	\N
6256	\N	4H1A	IA(214)	URA751	P	NF	THURSDAY	8	13:50:00	15:30:00	\N
6257	\N	4H1A	MT(H104)	UME754	P	VKS	THURSDAY	8	13:50:00	15:30:00	\N
6258	\N	4H1A	CAM(H107)	UME743	P	RJS	THURSDAY	8	13:50:00	15:30:00	\N
6259	\N	4R1A	E110	UHU047	T	PGAS-2(L410)	THURSDAY	8	13:50:00	14:40:00	First Week
6260	\N	4R1A	E110	UHU047	T	E103	THURSDAY	8	13:50:00	14:40:00	Second Week
6261	\N	4E1A	IOT(D206B)	UEI712	P	ROS	THURSDAY	9	14:40:00	16:20:00	First Week
6262	\N	4E1A	TFS(C225)	UEI712	P	DND	THURSDAY	9	14:40:00	16:20:00	Second Week
6263	\N	4S1A	BMC(C323)	UCS646	P	SSH	THURSDAY	9	14:40:00	16:20:00	\N
6264	\N	4S1A	ISD(C223)	UCS635	P	JPK	THURSDAY	9	14:40:00	16:20:00	\N
6265	4R1	\N	PGAS-2(L410)	UCT723	L	IS-2(L409)	THURSDAY	9	14:40:00	15:30:00	First Week
6266	4R1	\N	E103	UCT723	L	GA(L002)	THURSDAY	9	14:40:00	15:30:00	Second Week
6267	\N	4R1A	IS-2(L409)	UCT723	P	NS	THURSDAY	10	15:30:00	17:10:00	First Week
6268	\N	4R1A	GA(L002)	UCT723	P	SEW	THURSDAY	10	15:30:00	17:10:00	Second Week
6269	4O1	\N	B307	UEC642	L	B307	FRIDAY	3	09:40:00	10:30:00	First Week
6270	4O1	\N	B307	UEC642	L	F303	FRIDAY	3	09:40:00	10:30:00	Second Week
6271	4I1	\N	F206	UME708	L	F206	FRIDAY	4	10:30:00	11:20:00	First Week
6272	4I1	\N	F206	UME708	L	F110	FRIDAY	4	10:30:00	11:20:00	Second Week
6273	4G1	\N	F302	UBT837	L	F302	FRIDAY	4	10:30:00	11:20:00	First Week
6274	4G1	\N	F309	UBT837	L	F208	FRIDAY	4	10:30:00	11:20:00	Second Week
6275	4H1	\N	F206	URA753	L	F206	FRIDAY	5	11:20:00	12:10:00	First Week
6276	4H1	\N	F206	URA753	L	F207	FRIDAY	5	11:20:00	12:10:00	Second Week
6277	4H1	\N	F206	URA753	L	F110	FRIDAY	5	11:20:00	12:10:00	Week 3
6278	4H1	\N	F207	URA413	L	\N	FRIDAY	6	12:10:00	13:00:00	\N
6279	4H1	\N	F110	URA741	L	\N	FRIDAY	6	12:10:00	13:00:00	\N
6280	\N	4E1A	PE(C113)	UEI735	P	ABP	FRIDAY	8	13:50:00	15:30:00	\N
6281	4E1	\N	PE(C113)	-	L	_	FRIDAY	8	13:50:00	14:40:00	\N
6282	4E1	\N	?	?	L	\N	FRIDAY	10	15:30:00	16:20:00	\N
6283	4E1	\N	E307	UEI743	L	\N	FRIDAY	10	15:30:00	16:20:00	\N
6284	\N	4H1A	CSDE	UCS668	P	CSED	FRIDAY	10	15:30:00	17:10:00	First Week
6285	\N	4H1A	CAM(H107)	UCS668	P	SAT	FRIDAY	10	15:30:00	17:10:00	Second Week
6286	4Q1	\N	T101	UHU005	L	L302	MONDAY	7	13:00:00	13:50:00	First Week
6287	4Q1	\N	T101	UHU005	L	L002	MONDAY	7	13:00:00	13:50:00	Second Week
6288	4Q1	\N	T101	UHU005	L	L408	MONDAY	7	13:00:00	13:50:00	Week 3
6289	4Q1	\N	T101	UHU005	L	L106	MONDAY	7	13:00:00	13:50:00	Week 4
6290	4Q1	\N	T101	UHU005	L	L102	MONDAY	7	13:00:00	13:50:00	Week 5
6291	4Q1	\N	T101	UHU005	L	L103	MONDAY	7	13:00:00	13:50:00	Week 6
6292	4Q1	\N	T101	UHU005	L	L312	MONDAY	7	13:00:00	13:50:00	Week 7
6293	4Q1	\N	T101	UHU005	L	L402	MONDAY	7	13:00:00	13:50:00	Week 8
6294	4Q1	\N	T101	UHU005	L	L206	MONDAY	7	13:00:00	13:50:00	Week 9
6295	4Q1	\N	T101	UHU005	L	L009	MONDAY	7	13:00:00	13:50:00	Week 10
6296	\N	4C1A	L102	UCS750	P	GS	MONDAY	8	13:50:00	15:30:00	\N
6297	\N	4C1A	L103	UCS762	P	RAH	MONDAY	8	13:50:00	15:30:00	\N
6298	\N	4C1A	L429	UCS760	P	HMK	MONDAY	8	13:50:00	15:30:00	\N
6299	\N	4C2A	L102	UCS750	P	GS	MONDAY	8	13:50:00	15:30:00	\N
6300	\N	4C2A	L103	UCS762	P	RAH	MONDAY	8	13:50:00	15:30:00	\N
6301	\N	4C2A	L429	UCS760	P	HMK	MONDAY	8	13:50:00	15:30:00	\N
6302	\N	4C3A	L102	UCS750	P	GS	MONDAY	8	13:50:00	15:30:00	\N
6303	\N	4C3A	L103	UCS762	P	RAH	MONDAY	8	13:50:00	15:30:00	\N
6304	\N	4C3A	L429	UCS760	P	HMK	MONDAY	8	13:50:00	15:30:00	\N
6305	\N	4C4A	L002	UCS752	P	SSH	MONDAY	8	13:50:00	15:30:00	\N
6306	\N	4C4A	L408	UCS754	P	NRJ	MONDAY	8	13:50:00	15:30:00	\N
6307	\N	4C4A	L106	UCS758	P	ANJ	MONDAY	8	13:50:00	15:30:00	\N
6308	\N	4C4A	L102	UCS750	P	GS	MONDAY	8	13:50:00	15:30:00	\N
6309	\N	4C4A	L103	UCS762	P	RAH	MONDAY	8	13:50:00	15:30:00	\N
6310	\N	4C4A	L312	UCS760	P	ABS-CRA	MONDAY	8	13:50:00	15:30:00	\N
6311	\N	4Q1A	L302	UCS751	P	PSR	MONDAY	8	13:50:00	15:30:00	\N
6312	\N	4Q1A	L002	UCS752	P	SSH	MONDAY	8	13:50:00	15:30:00	\N
6313	\N	4Q1A	L408	UCS754	P	NRJ	MONDAY	8	13:50:00	15:30:00	\N
6314	\N	4Q1A	L106	UCS758	P	ANJ	MONDAY	8	13:50:00	15:30:00	\N
6315	\N	4Q1A	L102	UCS750	P	GS	MONDAY	8	13:50:00	15:30:00	\N
6316	\N	4Q1A	L103	UCS762	P	RAH	MONDAY	8	13:50:00	15:30:00	\N
6317	\N	4Q1A	L312	UCS760	P	ABS-CRA	MONDAY	8	13:50:00	15:30:00	\N
6318	\N	4Q1A	L402	UCS748	P	RKT	MONDAY	8	13:50:00	15:30:00	\N
6319	\N	4Q1A	L206	UCS745	P	SMG	MONDAY	8	13:50:00	15:30:00	\N
6320	\N	4Q1A	L009	UCS772	P	MAK	MONDAY	8	13:50:00	15:30:00	\N
6321	\N	4Q1E	L302	UCS751	P	PSR	MONDAY	8	13:50:00	15:30:00	\N
6322	\N	4Q1E	L002	UCS752	P	SSH	MONDAY	8	13:50:00	15:30:00	\N
6323	\N	4Q1E	L408	UCS754	P	NRJ	MONDAY	8	13:50:00	15:30:00	\N
6324	\N	4Q1E	L106	UCS758	P	ANJ	MONDAY	8	13:50:00	15:30:00	\N
6326	\N	4Q1E	L103	UCS762	P	RAH	MONDAY	8	13:50:00	15:30:00	\N
6327	\N	4Q1E	L312	UCS760	P	ABS-CRA	MONDAY	8	13:50:00	15:30:00	\N
6328	\N	4Q1E	L402	UCS748	P	RKT	MONDAY	8	13:50:00	15:30:00	\N
6329	\N	4Q1E	L206	UCS745	P	SMG	MONDAY	8	13:50:00	15:30:00	\N
6330	\N	4Q1E	L307	UCS772	P	SEW	MONDAY	8	13:50:00	15:30:00	\N
6331	\N	4Q2A	L302	UCS751	P	PSR	MONDAY	8	13:50:00	15:30:00	\N
6332	\N	4Q2A	L002	UCS752	P	SSH	MONDAY	8	13:50:00	15:30:00	\N
6333	\N	4Q2A	L408	UCS754	P	NRJ	MONDAY	8	13:50:00	15:30:00	\N
6334	\N	4Q2A	L106	UCS758	P	ANJ	MONDAY	8	13:50:00	15:30:00	\N
6335	\N	4Q2A	L102	UCS750	P	GS	MONDAY	8	13:50:00	15:30:00	\N
6336	\N	4Q2A	L103	UCS762	P	RAH	MONDAY	8	13:50:00	15:30:00	\N
6337	\N	4Q2A	L312	UCS760	P	ABS-CRA	MONDAY	8	13:50:00	15:30:00	\N
6338	\N	4Q2A	L308	UCS772	P	DEP-RA	MONDAY	8	13:50:00	15:30:00	\N
6339	\N	4Q2E	L302	UCS751	P	PSR	MONDAY	8	13:50:00	15:30:00	\N
6340	\N	4Q2E	L002	UCS752	P	SSH	MONDAY	8	13:50:00	15:30:00	\N
6341	\N	4Q2E	L408	UCS754	P	NRJ	MONDAY	8	13:50:00	15:30:00	\N
6342	\N	4Q2E	L106	UCS758	P	ANJ	MONDAY	8	13:50:00	15:30:00	\N
6343	\N	4Q2E	L102	UCS750	P	GS	MONDAY	8	13:50:00	15:30:00	\N
6344	\N	4Q2E	L103	UCS762	P	RAH	MONDAY	8	13:50:00	15:30:00	\N
6345	\N	4Q2E	L312	UCS760	P	ABS-CRA	MONDAY	8	13:50:00	15:30:00	\N
6346	\N	4Q2E	L313	UCS772	P	DPK-RA	MONDAY	8	13:50:00	15:30:00	\N
6347	4C2	\N	E104	UCS802	L	LP106	TUESDAY	4	10:30:00	11:20:00	First Week
6348	4C2	\N	E104	UCS802	L	E304	TUESDAY	4	10:30:00	11:20:00	Second Week
6349	4C2	\N	E104	UCS802	L	LP109	TUESDAY	4	10:30:00	11:20:00	Week 3
6350	4C2	\N	E104	UCS802	L	T101	TUESDAY	4	10:30:00	11:20:00	Week 4
6351	4C2	\N	E104	UCS802	L	E305	TUESDAY	4	10:30:00	11:20:00	Week 5
6352	4C2	\N	E104	UCS802	L	E308	TUESDAY	4	10:30:00	11:20:00	Week 6
6353	4C2	\N	E104	UCS802	L	E101	TUESDAY	4	10:30:00	11:20:00	Week 7
6354	4C2	\N	E104	UCS802	L	E205	TUESDAY	4	10:30:00	11:20:00	Week 8
6355	4C2	\N	E104	UCS802	L	F105	TUESDAY	4	10:30:00	11:20:00	Week 9
6356	4C2	\N	E104	UCS802	L	E104	TUESDAY	4	10:30:00	11:20:00	Week 10
6357	4C2	\N	E104	UCS802	L	LE101	TUESDAY	4	10:30:00	11:20:00	Week 11
6358	4Q1	\N	T101	UCS802	L	LP106	TUESDAY	4	10:30:00	11:20:00	First Week
6359	4Q1	\N	T101	UCS802	L	E304	TUESDAY	4	10:30:00	11:20:00	Second Week
6360	4Q1	\N	T101	UCS802	L	LP109	TUESDAY	4	10:30:00	11:20:00	Week 3
6361	4Q1	\N	T101	UCS802	L	T101	TUESDAY	4	10:30:00	11:20:00	Week 4
6362	4Q1	\N	T101	UCS802	L	E305	TUESDAY	4	10:30:00	11:20:00	Week 5
6363	4Q1	\N	T101	UCS802	L	E308	TUESDAY	4	10:30:00	11:20:00	Week 6
6364	4Q1	\N	T101	UCS802	L	E101	TUESDAY	4	10:30:00	11:20:00	Week 7
6365	4Q1	\N	T101	UCS802	L	F112	TUESDAY	4	10:30:00	11:20:00	Week 8
6366	4Q1	\N	T101	UCS802	L	F304	TUESDAY	4	10:30:00	11:20:00	Week 9
6367	4Q1	\N	T101	UCS802	L	E107	TUESDAY	4	10:30:00	11:20:00	Week 10
6368	4Q1	\N	T101	UCS802	L	LT101	TUESDAY	4	10:30:00	11:20:00	Week 11
6369	4C1	\N	LP106	UCS751	L	LP106	TUESDAY	5	11:20:00	12:10:00	\N
6370	4C1	\N	E304	UCS752	L	E304	TUESDAY	5	11:20:00	12:10:00	\N
6371	4C1	\N	LP109	UCS754	L	LP109	TUESDAY	5	11:20:00	12:10:00	\N
6372	4C1	\N	T101	UCS758	L	T101	TUESDAY	5	11:20:00	12:10:00	\N
6373	4C1	\N	E305	UCS750	L	E305	TUESDAY	5	11:20:00	12:10:00	\N
6374	4C1	\N	E308	UCS762	L	E308	TUESDAY	5	11:20:00	12:10:00	\N
6375	4C1	\N	E101	UCS760	L	E101	TUESDAY	5	11:20:00	12:10:00	\N
6376	4C1	\N	E205	UCS748	L	E205	TUESDAY	5	11:20:00	12:10:00	\N
6377	4C1	\N	F105	UCS745	L	F105	TUESDAY	5	11:20:00	12:10:00	\N
6378	4C1	\N	E104	UCS772	L	E104	TUESDAY	5	11:20:00	12:10:00	\N
6379	4C1	\N	LE101	UMC743	L	LE101	TUESDAY	5	11:20:00	12:10:00	\N
6380	4C2	\N	LP106	UCS751	L	LP106	TUESDAY	5	11:20:00	12:10:00	\N
6381	4C2	\N	E304	UCS752	L	E304	TUESDAY	5	11:20:00	12:10:00	\N
6382	4C2	\N	LP109	UCS754	L	LP109	TUESDAY	5	11:20:00	12:10:00	\N
6383	4C2	\N	T101	UCS758	L	T101	TUESDAY	5	11:20:00	12:10:00	\N
6384	4C2	\N	E305	UCS750	L	E305	TUESDAY	5	11:20:00	12:10:00	\N
6385	4C2	\N	E308	UCS762	L	E308	TUESDAY	5	11:20:00	12:10:00	\N
6386	4C2	\N	E101	UCS760	L	E101	TUESDAY	5	11:20:00	12:10:00	\N
6387	4C2	\N	E205	UCS748	L	E205	TUESDAY	5	11:20:00	12:10:00	\N
6388	4C2	\N	F105	UCS745	L	F105	TUESDAY	5	11:20:00	12:10:00	\N
6389	4C2	\N	E104	UCS772	L	E104	TUESDAY	5	11:20:00	12:10:00	\N
6390	4C2	\N	LE101	UMC743	L	LE101	TUESDAY	5	11:20:00	12:10:00	\N
6391	4C3	\N	LP106	UCS751	L	LP106	TUESDAY	5	11:20:00	12:10:00	\N
6392	4C3	\N	E304	UCS752	L	E304	TUESDAY	5	11:20:00	12:10:00	\N
6393	4C3	\N	LP109	UCS754	L	LP109	TUESDAY	5	11:20:00	12:10:00	\N
6394	4C3	\N	T101	UCS758	L	T101	TUESDAY	5	11:20:00	12:10:00	\N
6395	4C3	\N	E305	UCS750	L	E305	TUESDAY	5	11:20:00	12:10:00	\N
6396	4C3	\N	E308	UCS762	L	E308	TUESDAY	5	11:20:00	12:10:00	\N
6397	4C3	\N	E101	UCS760	L	E101	TUESDAY	5	11:20:00	12:10:00	\N
6398	4C3	\N	E205	UCS748	L	E205	TUESDAY	5	11:20:00	12:10:00	\N
6399	4C3	\N	F105	UCS745	L	F105	TUESDAY	5	11:20:00	12:10:00	\N
6400	4C3	\N	E105	UCS772	L	E105	TUESDAY	5	11:20:00	12:10:00	\N
6401	4C3	\N	LE101	UMC743	L	LE101	TUESDAY	5	11:20:00	12:10:00	\N
6402	4C4	\N	LP106	UCS751	L	LP106	TUESDAY	5	11:20:00	12:10:00	\N
6403	4C4	\N	E304	UCS752	L	E304	TUESDAY	5	11:20:00	12:10:00	\N
6404	4C4	\N	LP109	UCS754	L	LP109	TUESDAY	5	11:20:00	12:10:00	\N
6405	4C4	\N	T101	UCS758	L	T101	TUESDAY	5	11:20:00	12:10:00	\N
6406	4C4	\N	E305	UCS750	L	E305	TUESDAY	5	11:20:00	12:10:00	\N
6407	4C4	\N	E308	UCS762	L	E308	TUESDAY	5	11:20:00	12:10:00	\N
6408	4C4	\N	E101	UCS760	L	E101	TUESDAY	5	11:20:00	12:10:00	\N
6409	4C4	\N	E205	UCS748	L	E205	TUESDAY	5	11:20:00	12:10:00	\N
6410	4C4	\N	F304	UCS745	L	F304	TUESDAY	5	11:20:00	12:10:00	\N
6411	4C4	\N	E105	UCS772	L	E105	TUESDAY	5	11:20:00	12:10:00	\N
6412	4C4	\N	LE101	UMC743	L	LE101	TUESDAY	5	11:20:00	12:10:00	\N
6413	4Q1	\N	LP106	UCS751	L	LP106	TUESDAY	5	11:20:00	12:10:00	\N
6414	4Q1	\N	E304	UCS752	L	E304	TUESDAY	5	11:20:00	12:10:00	\N
6415	4Q1	\N	LP109	UCS754	L	LP109	TUESDAY	5	11:20:00	12:10:00	\N
6416	4Q1	\N	T101	UCS758	L	T101	TUESDAY	5	11:20:00	12:10:00	\N
6417	4Q1	\N	E305	UCS750	L	E305	TUESDAY	5	11:20:00	12:10:00	\N
6418	4Q1	\N	E308	UCS762	L	E308	TUESDAY	5	11:20:00	12:10:00	\N
6419	4Q1	\N	E101	UCS760	L	E101	TUESDAY	5	11:20:00	12:10:00	\N
6420	4Q1	\N	F112	UCS748	L	F112	TUESDAY	5	11:20:00	12:10:00	\N
6421	4Q1	\N	F304	UCS745	L	F304	TUESDAY	5	11:20:00	12:10:00	\N
6422	4Q1	\N	E107	UCS772	L	E107	TUESDAY	5	11:20:00	12:10:00	\N
6423	4Q1	\N	LT101	UMC743	L	LE101	TUESDAY	5	11:20:00	12:10:00	\N
6424	4Q2	\N	LP106	UCS751	L	LP106	TUESDAY	5	11:20:00	12:10:00	\N
6425	4Q2	\N	E304	UCS752	L	E304	TUESDAY	5	11:20:00	12:10:00	\N
6426	4Q2	\N	LP109	UCS754	L	LP109	TUESDAY	5	11:20:00	12:10:00	\N
6427	4Q2	\N	T101	UCS758	L	T101	TUESDAY	5	11:20:00	12:10:00	\N
6428	4Q2	\N	E305	UCS750	L	E305	TUESDAY	5	11:20:00	12:10:00	\N
6429	4Q2	\N	E308	UCS762	L	E308	TUESDAY	5	11:20:00	12:10:00	\N
6430	4Q2	\N	E101	UCS760	L	E101	TUESDAY	5	11:20:00	12:10:00	\N
6431	4Q2	\N	F112	UCS748	L	F112	TUESDAY	5	11:20:00	12:10:00	\N
6432	4Q2	\N	F304	UCS745	L	F304	TUESDAY	5	11:20:00	12:10:00	\N
6433	4Q2	\N	E107	UCS772	L	E107	TUESDAY	5	11:20:00	12:10:00	\N
6434	4Q2	\N	LE101	UMC743	L	LT102	TUESDAY	5	11:20:00	12:10:00	\N
6435	4C1	\N	E304	UCS752	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6436	4C1	\N	LP109	UCS754	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6437	4C1	\N	T101	UCS758	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6438	4C1	\N	E305	UCS750	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6439	4C1	\N	E308	UCS762	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6440	4C1	\N	E101	UCS760	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6441	4C1	\N	E205	UCS748	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6442	4C1	\N	F105	UCS745	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6443	4C1	\N	E104	UCS772	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6444	4C1	\N	LE101	UMC743	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6445	4C2	\N	E304	UCS752	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6446	4C2	\N	LP109	UCS754	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6447	4C2	\N	T101	UCS758	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6448	4C2	\N	E305	UCS750	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6449	4C2	\N	E308	UCS762	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6450	4C2	\N	E101	UCS760	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6451	4C2	\N	E205	UCS748	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6452	4C2	\N	F105	UCS745	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6453	4C2	\N	E104	UCS772	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6454	4C2	\N	LE101	UMC743	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6455	4C3	\N	E304	UCS752	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6456	4C3	\N	LP109	UCS754	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6457	4C3	\N	T101	UCS758	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6458	4C3	\N	E305	UCS750	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6459	4C3	\N	E308	UCS762	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6460	4C3	\N	E101	UCS760	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6461	4C3	\N	E205	UCS748	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6462	4C3	\N	F105	UCS745	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6463	4C3	\N	E105	UCS772	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6464	4C3	\N	LE101	UMC743	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6465	4C4	\N	E304	UCS752	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6466	4C4	\N	LP109	UCS754	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6467	4C4	\N	T101	UCS758	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6468	4C4	\N	E305	UCS750	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6469	4C4	\N	E308	UCS762	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6470	4C4	\N	E101	UCS760	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6471	4C4	\N	E205	UCS748	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6472	4C4	\N	F304	UCS745	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6473	4C4	\N	E105	UCS772	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6474	4C4	\N	LE101	UMC743	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6475	4Q1	\N	E304	UCS752	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6476	4Q1	\N	LP109	UCS754	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6477	4Q1	\N	T101	UCS758	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6478	4Q1	\N	E305	UCS750	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6479	4Q1	\N	E308	UCS762	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6480	4Q1	\N	E101	UCS760	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6481	4Q1	\N	F112	UCS748	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6482	4Q1	\N	F304	UCS745	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6483	4Q1	\N	E107	UCS772	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6484	4Q1	\N	LE101	UMC743	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6485	4Q2	\N	E304	UCS752	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6486	4Q2	\N	LP109	UCS754	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6487	4Q2	\N	T101	UCS758	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6488	4Q2	\N	E305	UCS750	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6489	4Q2	\N	E308	UCS762	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6490	4Q2	\N	E101	UCS760	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6491	4Q2	\N	F112	UCS748	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6492	4Q2	\N	F304	UCS745	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6493	4Q2	\N	E107	UCS772	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6494	4Q2	\N	LT102	UMC743	L	\N	TUESDAY	6	12:10:00	13:00:00	\N
6495	4C4	\N	T101	UCS802	L	L102	TUESDAY	9	14:40:00	15:30:00	First Week
6496	4C4	\N	T101	UCS802	L	L401	TUESDAY	9	14:40:00	15:30:00	Second Week
6497	\N	4C3A	L102	UCS751	P	PSR	TUESDAY	10	15:30:00	17:10:00	\N
6498	\N	4C3A	L409	UCS748	P	RKT	TUESDAY	10	15:30:00	17:10:00	\N
6499	\N	4C3A	L206	UCS745	P	VJY	TUESDAY	10	15:30:00	17:10:00	\N
6500	\N	4C3A	L307	UCS772	P	GEK	TUESDAY	10	15:30:00	17:10:00	\N
6501	\N	4C3E	L102	UCS751	P	PSR	TUESDAY	10	15:30:00	17:10:00	\N
6502	\N	4C3E	L409	UCS748	P	RKT	TUESDAY	10	15:30:00	17:10:00	\N
6503	\N	4C3E	L206	UCS745	P	VJY	TUESDAY	10	15:30:00	17:10:00	\N
6504	\N	4C3E	L009	UCS772	P	MAK	TUESDAY	10	15:30:00	17:10:00	\N
6505	\N	4C3F	L102	UCS751	P	PSR	TUESDAY	10	15:30:00	17:10:00	\N
6506	\N	4C3F	L409	UCS748	P	RKT	TUESDAY	10	15:30:00	17:10:00	\N
6507	\N	4C3F	L207	UCS745	P	RIA-RA	TUESDAY	10	15:30:00	17:10:00	\N
6508	\N	4C3F	L009	UCS772	P	MAK	TUESDAY	10	15:30:00	17:10:00	\N
6509	\N	4C3H	L102	UCS751	P	PSR	TUESDAY	10	15:30:00	17:10:00	\N
6510	\N	4C3H	L409	UCS748	P	RKT	TUESDAY	10	15:30:00	17:10:00	\N
6511	\N	4C3H	L207	UCS745	P	RIA-RA	TUESDAY	10	15:30:00	17:10:00	\N
6512	\N	4C3H	L308	UCS772	P	SEW	TUESDAY	10	15:30:00	17:10:00	\N
6513	\N	4C4A	L102	UCS751	P	PSR	TUESDAY	10	15:30:00	17:10:00	First Week
6514	\N	4C4A	L401	UCS751	P	JYT	TUESDAY	10	15:30:00	17:10:00	Second Week
6515	\N	4C2H	L302	UCS751	P	PSR	WEDNESDAY	3	09:40:00	11:20:00	First Week
6516	\N	4C2H	L307	UCS751	P	DPK-RA	WEDNESDAY	3	09:40:00	11:20:00	Second Week
6517	4Q2	\N	T101	UCS802	L	L402	WEDNESDAY	4	10:30:00	11:20:00	First Week
6518	4Q2	\N	T101	UCS802	L	L206	WEDNESDAY	4	10:30:00	11:20:00	Second Week
6519	\N	4Q2A	L402	UCS748	P	RKT	WEDNESDAY	5	11:20:00	13:00:00	First Week
6520	\N	4Q2A	L206	UCS748	P	RIA-RA	WEDNESDAY	5	11:20:00	13:00:00	Second Week
6521	4C1	\N	\N	LC15	L	L302	THURSDAY	4	10:30:00	11:20:00	First Week
6522	4C1	\N	\N	LC15	L	L002	THURSDAY	4	10:30:00	11:20:00	Second Week
6523	4C1	\N	\N	LC15	L	L408	THURSDAY	4	10:30:00	11:20:00	Week 3
6524	4C1	\N	\N	LC15	L	L102	THURSDAY	4	10:30:00	11:20:00	Week 4
6525	4C1	\N	\N	LC15	L	L430	THURSDAY	4	10:30:00	11:20:00	Week 5
6526	4C1	\N	\N	LC15	L	L206	THURSDAY	4	10:30:00	11:20:00	Week 6
6527	4C1	\N	\N	LC15	L	L009	THURSDAY	4	10:30:00	11:20:00	Week 7
6528	4C2	\N	E104	UCS802	L	L002	THURSDAY	4	10:30:00	11:20:00	First Week
6529	4C2	\N	E104	UCS802	L	L408	THURSDAY	4	10:30:00	11:20:00	Second Week
6530	4C2	\N	E104	UCS802	L	L102	THURSDAY	4	10:30:00	11:20:00	Week 3
6531	4C2	\N	E104	UCS802	L	L105	THURSDAY	4	10:30:00	11:20:00	Week 4
6532	4C2	\N	E104	UCS802	L	L207	THURSDAY	4	10:30:00	11:20:00	Week 5
6533	4C2	\N	E104	UCS802	L	L313	THURSDAY	4	10:30:00	11:20:00	Week 6
6534	\N	4C1A	L302	UCS751	P	PSR	THURSDAY	5	11:20:00	13:00:00	\N
6535	\N	4C1A	L002	UCS752	P	SSH	THURSDAY	5	11:20:00	13:00:00	\N
6536	\N	4C1A	L408	UCS754	P	NRJ	THURSDAY	5	11:20:00	13:00:00	\N
6537	\N	4C1A	L102	UCS758	P	ANJ	THURSDAY	5	11:20:00	13:00:00	\N
6538	\N	4C1A	L430	UCS748	P	RKT	THURSDAY	5	11:20:00	13:00:00	\N
6539	\N	4C1A	L206	UCS745	P	SMG	THURSDAY	5	11:20:00	13:00:00	\N
6540	\N	4C1A	L307	UCS772	P	GEK	THURSDAY	5	11:20:00	13:00:00	\N
6541	\N	4C1E	L302	UCS751	P	PSR	THURSDAY	5	11:20:00	13:00:00	\N
6542	\N	4C1E	L002	UCS752	P	SSH	THURSDAY	5	11:20:00	13:00:00	\N
6543	\N	4C1E	L408	UCS754	P	NRJ	THURSDAY	5	11:20:00	13:00:00	\N
6544	\N	4C1E	L102	UCS758	P	ANJ	THURSDAY	5	11:20:00	13:00:00	\N
6545	\N	4C1E	L430	UCS748	P	RKT	THURSDAY	5	11:20:00	13:00:00	\N
6546	\N	4C1E	L206	UCS745	P	SMG	THURSDAY	5	11:20:00	13:00:00	\N
6547	\N	4C1E	L009	UCS772	P	MAK	THURSDAY	5	11:20:00	13:00:00	\N
6548	\N	4C1H	L302	UCS751	P	PSR	THURSDAY	5	11:20:00	13:00:00	\N
6549	\N	4C1H	L002	UCS752	P	SSH	THURSDAY	5	11:20:00	13:00:00	\N
6550	\N	4C1H	L408	UCS754	P	NRJ	THURSDAY	5	11:20:00	13:00:00	\N
6551	\N	4C1H	L102	UCS758	P	ANJ	THURSDAY	5	11:20:00	13:00:00	\N
6552	\N	4C1H	L430	UCS748	P	RKT	THURSDAY	5	11:20:00	13:00:00	\N
6553	\N	4C1H	L206	UCS745	P	SMG	THURSDAY	5	11:20:00	13:00:00	\N
6554	\N	4C1H	L308	UCS772	P	SEW	THURSDAY	5	11:20:00	13:00:00	\N
6555	\N	4C2A	L002	UCS752	P	SSH	THURSDAY	5	11:20:00	13:00:00	\N
6556	\N	4C2A	L408	UCS754	P	NRJ	THURSDAY	5	11:20:00	13:00:00	\N
6557	\N	4C2A	L102	UCS758	P	ANJ	THURSDAY	5	11:20:00	13:00:00	\N
6558	\N	4C2A	L105	UCS748	P	JYT	THURSDAY	5	11:20:00	13:00:00	\N
6559	\N	4C2A	L207	UCS745	P	VJY	THURSDAY	5	11:20:00	13:00:00	\N
6560	\N	4C2A	L313	UCS772	P	DEP-RA	THURSDAY	5	11:20:00	13:00:00	\N
6561	\N	4C2E	L002	UCS752	P	SSH	THURSDAY	5	11:20:00	13:00:00	\N
6562	\N	4C2E	L408	UCS754	P	NRJ	THURSDAY	5	11:20:00	13:00:00	\N
6563	\N	4C2E	L102	UCS758	P	ANJ	THURSDAY	5	11:20:00	13:00:00	\N
6564	\N	4C2E	L105	UCS748	P	JYT	THURSDAY	5	11:20:00	13:00:00	\N
6565	\N	4C2E	L207	UCS745	P	VJY	THURSDAY	5	11:20:00	13:00:00	\N
6566	\N	4C2E	L312	UCS772	P	DPK-RA	THURSDAY	5	11:20:00	13:00:00	\N
6567	\N	4C2F	L002	UCS752	P	SSH	THURSDAY	5	11:20:00	13:00:00	\N
6568	\N	4C2F	L408	UCS754	P	NRJ	THURSDAY	5	11:20:00	13:00:00	\N
6569	\N	4C2F	L102	UCS758	P	ANJ	THURSDAY	5	11:20:00	13:00:00	\N
6570	\N	4C2F	L105	UCS748	P	JYT	THURSDAY	5	11:20:00	13:00:00	\N
6571	\N	4C2F	L409	UCS745	P	RIA-RA	THURSDAY	5	11:20:00	13:00:00	\N
6572	\N	4C2F	L312	UCS772	P	DPK-RA	THURSDAY	5	11:20:00	13:00:00	\N
6573	\N	4C2H	L002	UCS752	P	SSH	THURSDAY	5	11:20:00	13:00:00	\N
6574	\N	4C2H	L408	UCS754	P	NRJ	THURSDAY	5	11:20:00	13:00:00	\N
6575	\N	4C2H	L102	UCS758	P	ANJ	THURSDAY	5	11:20:00	13:00:00	\N
6576	\N	4C2H	L105	UCS748	P	JYT	THURSDAY	5	11:20:00	13:00:00	\N
6577	\N	4C2H	L409	UCS745	P	RIA-RA	THURSDAY	5	11:20:00	13:00:00	\N
6578	\N	4C3A	L002	UCS752	P	SSH	THURSDAY	5	11:20:00	13:00:00	\N
6579	\N	4C3A	L408	UCS754	P	NRJ	THURSDAY	5	11:20:00	13:00:00	\N
6580	\N	4C3A	L102	UCS758	P	ANJ	THURSDAY	5	11:20:00	13:00:00	\N
6581	\N	4C4A	L206	UCS745	P	RIA-RA	FRIDAY	10	15:30:00	17:10:00	First Week
6582	\N	4C4A	L009	UCS745	P	MAK	FRIDAY	10	15:30:00	17:10:00	Second Week
6583	\N	4C4E	L206	UCS745	P	RIA-RA	FRIDAY	10	15:30:00	17:10:00	First Week
6584	\N	4C4E	L307	UCS745	P	DPK-RA	FRIDAY	10	15:30:00	17:10:00	Second Week
\.


--
-- Name: booking_request_booking_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.booking_request_booking_id_seq', 1, false);


--
-- Name: course_elective_elective_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.course_elective_elective_id_seq', 456, true);


--
-- Name: timetable_timetable_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.timetable_timetable_id_seq', 6585, true);


--
-- Name: batch batch_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.batch
    ADD CONSTRAINT batch_pkey PRIMARY KEY (batch_id);


--
-- Name: booking_batch booking_batch_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.booking_batch
    ADD CONSTRAINT booking_batch_pkey PRIMARY KEY (booking_id, batch_id);


--
-- Name: booking_request booking_request_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.booking_request
    ADD CONSTRAINT booking_request_pkey PRIMARY KEY (booking_id);


--
-- Name: classroom classroom_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.classroom
    ADD CONSTRAINT classroom_pkey PRIMARY KEY (classroom_id);


--
-- Name: classroom_unassigned classroom_unassigned_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.classroom_unassigned
    ADD CONSTRAINT classroom_unassigned_pkey PRIMARY KEY (classroom_id);


--
-- Name: course_elective course_elective_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.course_elective
    ADD CONSTRAINT course_elective_pkey PRIMARY KEY (elective_id);


--
-- Name: course course_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.course
    ADD CONSTRAINT course_pkey PRIMARY KEY (course_id);


--
-- Name: instructor instructor_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.instructor
    ADD CONSTRAINT instructor_pkey PRIMARY KEY (faculty_code);


--
-- Name: lecture_group lecture_group_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.lecture_group
    ADD CONSTRAINT lecture_group_pkey PRIMARY KEY (group_id);


--
-- Name: timetable timetable_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.timetable
    ADD CONSTRAINT timetable_pkey PRIMARY KEY (timetable_id);


--
-- Name: course_elective unq_course_elective; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.course_elective
    ADD CONSTRAINT unq_course_elective UNIQUE (course_id, program, basket_name);


--
-- Name: idx_timetable_batch_day_slot; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_timetable_batch_day_slot ON public.timetable USING btree (batch_id, day_of_week, slot_no);


--
-- Name: idx_timetable_faculty_code; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_timetable_faculty_code ON public.timetable USING btree (faculty_code);


--
-- Name: booking_request trg_booking_conflict; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_booking_conflict BEFORE INSERT OR UPDATE ON public.booking_request FOR EACH ROW EXECUTE FUNCTION public.trg_booking_conflict();


--
-- Name: timetable trg_room_double_book; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_room_double_book BEFORE INSERT OR UPDATE ON public.timetable FOR EACH ROW EXECUTE FUNCTION public.trg_prevent_room_double_booking();


--
-- Name: batch batch_group_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.batch
    ADD CONSTRAINT batch_group_id_fkey FOREIGN KEY (group_id) REFERENCES public.lecture_group(group_id);


--
-- Name: booking_batch booking_batch_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.booking_batch
    ADD CONSTRAINT booking_batch_batch_id_fkey FOREIGN KEY (batch_id) REFERENCES public.batch(batch_id);


--
-- Name: booking_batch booking_batch_booking_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.booking_batch
    ADD CONSTRAINT booking_batch_booking_id_fkey FOREIGN KEY (booking_id) REFERENCES public.booking_request(booking_id);


--
-- Name: booking_request booking_request_classroom_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.booking_request
    ADD CONSTRAINT booking_request_classroom_id_fkey FOREIGN KEY (classroom_id) REFERENCES public.classroom(classroom_id);


--
-- Name: booking_request booking_request_faculty_code_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.booking_request
    ADD CONSTRAINT booking_request_faculty_code_fkey FOREIGN KEY (faculty_code) REFERENCES public.instructor(faculty_code);


--
-- Name: course_elective course_elective_course_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.course_elective
    ADD CONSTRAINT course_elective_course_id_fkey FOREIGN KEY (course_id) REFERENCES public.course(course_id) ON DELETE CASCADE;


--
-- Name: timetable timetable_batch_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.timetable
    ADD CONSTRAINT timetable_batch_id_fkey FOREIGN KEY (batch_id) REFERENCES public.batch(batch_id);


--
-- Name: timetable timetable_classroom_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.timetable
    ADD CONSTRAINT timetable_classroom_id_fkey FOREIGN KEY (classroom_id) REFERENCES public.classroom(classroom_id);


--
-- Name: timetable timetable_course_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.timetable
    ADD CONSTRAINT timetable_course_id_fkey FOREIGN KEY (course_id) REFERENCES public.course(course_id);


--
-- Name: timetable timetable_faculty_code_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.timetable
    ADD CONSTRAINT timetable_faculty_code_fkey FOREIGN KEY (faculty_code) REFERENCES public.instructor(faculty_code);


--
-- Name: timetable timetable_group_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.timetable
    ADD CONSTRAINT timetable_group_id_fkey FOREIGN KEY (group_id) REFERENCES public.lecture_group(group_id);


--
-- PostgreSQL database dump complete
--

\unrestrict oOUbsdocyNmqX8eRrD10k8ruAfTBEd4wMPI6LEgRDPwvjjsVRJUudugbJMXPqO5

