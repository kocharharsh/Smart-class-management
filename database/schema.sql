--
-- PostgreSQL database dump
--

\restrict 2VJWnBMjue9zMY5VJogehYi4qA5iw7ka9ANqdR9w3toatPlUhZ1yYBmnbfnxttD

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
-- Name: course; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.course (
    course_id character varying(6) NOT NULL,
    course_name character varying(120) NOT NULL,
    lecture_hrs integer,
    tutorial_hrs integer,
    practical_hrs integer,
    credits numeric(3,1),
    department character varying(60) DEFAULT 'First Year'::character varying
);


--
-- Name: instructor; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.instructor (
    faculty_code character varying(10) NOT NULL,
    full_name character varying(100),
    email character varying(100),
    phone_no character varying(15),
    department character varying(60)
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
    classroom_id character varying(20) NOT NULL,
    course_id character varying(6) NOT NULL,
    session_type character(1) NOT NULL,
    faculty_code character varying(10),
    day_of_week character varying(10) NOT NULL,
    slot_no integer NOT NULL,
    start_time time without time zone NOT NULL,
    end_time time without time zone NOT NULL,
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
    i.full_name AS faculty_name
   FROM ((((public.timetable t
     JOIN public.lecture_group lg ON (((lg.group_id)::text = (t.group_id)::text)))
     JOIN public.course c ON (((c.course_id)::text = (t.course_id)::text)))
     JOIN public.classroom cl ON (((cl.classroom_id)::text = (t.classroom_id)::text)))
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
    i.full_name AS faculty_name
   FROM ((((public.timetable t
     JOIN public.batch b ON (((b.batch_id)::text = (t.batch_id)::text)))
     JOIN public.course c ON (((c.course_id)::text = (t.course_id)::text)))
     JOIN public.classroom cl ON (((cl.classroom_id)::text = (t.classroom_id)::text)))
     LEFT JOIN public.instructor i ON (((i.faculty_code)::text = (t.faculty_code)::text)))
  WHERE (t.session_type = ANY (ARRAY['T'::bpchar, 'P'::bpchar]));


--
-- Name: booking_request booking_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.booking_request ALTER COLUMN booking_id SET DEFAULT nextval('public.booking_request_booking_id_seq'::regclass);


--
-- Name: timetable timetable_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.timetable ALTER COLUMN timetable_id SET DEFAULT nextval('public.timetable_timetable_id_seq'::regclass);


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
-- Name: idx_timetable_lecture_unique; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_timetable_lecture_unique ON public.timetable USING btree (group_id, day_of_week, slot_no) WHERE (session_type = 'L'::bpchar);


--
-- Name: idx_timetable_tp_unique; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX idx_timetable_tp_unique ON public.timetable USING btree (batch_id, day_of_week, slot_no) WHERE (session_type = ANY (ARRAY['T'::bpchar, 'P'::bpchar]));


--
-- Name: uniq_batch_slot; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uniq_batch_slot ON public.timetable USING btree (batch_id, day_of_week, slot_no) WHERE (session_type = ANY (ARRAY['T'::bpchar, 'P'::bpchar]));


--
-- Name: uniq_group_slot; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uniq_group_slot ON public.timetable USING btree (group_id, day_of_week, slot_no) WHERE (session_type = 'L'::bpchar);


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

\unrestrict 2VJWnBMjue9zMY5VJogehYi4qA5iw7ka9ANqdR9w3toatPlUhZ1yYBmnbfnxttD

