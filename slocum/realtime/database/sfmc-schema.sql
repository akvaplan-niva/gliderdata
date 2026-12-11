--
-- PostgreSQL database dump
--

-- Dumped from database version 13.14 (Ubuntu 13.14-1.pgdg22.04+1)
-- Dumped by pg_dump version 13.14 (Ubuntu 13.14-1.pgdg22.04+1)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: get_active_deployment_quartile_data(integer, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_active_deployment_quartile_data(in_deployment_id integer, in_sensor_type_id integer) RETURNS SETOF record
    LANGUAGE plpgsql
    AS $$
DECLARE
BEGIN
    RETURN QUERY
    SELECT
        quartile,
        avg(sensor_value) AS avgSensorValue
    FROM (
        SELECT
            sensor_value,
            ntile(4) OVER (ORDER BY sensor_value) AS quartile
        FROM
            sensor_data_file_samples
        LEFT JOIN gliders ON gliders.id = sensor_data_file_samples.glider_id
        LEFT JOIN glider_deployments ON glider_deployments.glider_id = gliders.id
    WHERE
        sensor_type_id = in_sensor_type_id
        AND glider_deployments.id = in_deployment_id
        AND sensor_data_file_samples.time >= glider_deployments.start_date_time
        AND glider_deployments.state = 'ACTIVE') x
    GROUP BY
        quartile
    ORDER BY
        quartile;
END
$$;


--
-- Name: notify_delete_trigger(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.notify_delete_trigger() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE
BEGIN
    EXECUTE 'NOTIFY ' || TG_TABLE_NAME || '_' || TG_OP || ', ' || quote_literal(cast(OLD.id AS text));
    RETURN OLD;
END;
$$;


--
-- Name: notify_insert_update_trigger(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.notify_insert_update_trigger() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE
BEGIN
    EXECUTE 'NOTIFY ' || TG_TABLE_NAME || '_' || TG_OP || ', ' || quote_literal(cast(NEW.id AS text));
    RETURN NEW;
END;
$$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: abort_plans; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.abort_plans (
    id bigint NOT NULL,
    name character varying(255) NOT NULL,
    created_by_username character varying(255) NOT NULL,
    last_modified_by_username character varying(255),
    creation_date_time timestamp without time zone NOT NULL,
    modification_date_time timestamp without time zone,
    group_id bigint NOT NULL,
    locked boolean NOT NULL,
    locked_by_username character varying(255),
    date_time_of_lock timestamp without time zone,
    under_volts real NOT NULL,
    use_max_waypoint_distance boolean NOT NULL,
    max_waypoint_distance real
);


--
-- Name: abort_plans_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.abort_plans_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: abort_plans_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.abort_plans_id_seq OWNED BY public.abort_plans.id;


--
-- Name: ad_details_user_customizations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ad_details_user_customizations (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    display_map_events boolean NOT NULL,
    display_surfacings boolean NOT NULL,
    display_surface_sensor_values boolean NOT NULL,
    display_science_plots boolean NOT NULL
);


--
-- Name: ad_details_user_customizations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.ad_details_user_customizations_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: ad_details_user_customizations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.ad_details_user_customizations_id_seq OWNED BY public.ad_details_user_customizations.id;


--
-- Name: addv_options_states; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.addv_options_states (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    glider_deployment_id bigint NOT NULL,
    plot_by character varying(255) NOT NULL,
    timeframe character varying(255) NOT NULL,
    num_last_legs integer,
    selected_non_ud_pt_id bigint,
    selected_ud_pt_id bigint,
    start_date_time timestamp without time zone,
    end_date_time timestamp without time zone,
    mission_number_long_name character varying(255)
);


--
-- Name: addv_options_states_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.addv_options_states_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: addv_options_states_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.addv_options_states_id_seq OWNED BY public.addv_options_states.id;


--
-- Name: addv_pt_sensor_viz_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.addv_pt_sensor_viz_settings (
    id bigint NOT NULL,
    addv_options_state_id bigint NOT NULL,
    sensor_type_id bigint NOT NULL,
    presentation_style character varying(255) NOT NULL
);


--
-- Name: addv_pt_sensor_viz_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.addv_pt_sensor_viz_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: addv_pt_sensor_viz_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.addv_pt_sensor_viz_settings_id_seq OWNED BY public.addv_pt_sensor_viz_settings.id;


--
-- Name: addv_sensor_selection_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.addv_sensor_selection_settings (
    id bigint NOT NULL,
    addv_options_state_id bigint NOT NULL,
    sensor_type_id bigint NOT NULL,
    presentation_style character varying(255) NOT NULL,
    color_name character varying(255) NOT NULL
);


--
-- Name: addv_sensor_selection_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.addv_sensor_selection_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: addv_sensor_selection_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.addv_sensor_selection_settings_id_seq OWNED BY public.addv_sensor_selection_settings.id;


--
-- Name: admin_messages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.admin_messages (
    id bigint NOT NULL,
    message character varying(255) NOT NULL,
    communicate_wout_authentication boolean NOT NULL,
    date_time_of_message timestamp without time zone NOT NULL
);


--
-- Name: admin_messages_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.admin_messages_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: admin_messages_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.admin_messages_id_seq OWNED BY public.admin_messages.id;


--
-- Name: api_keys; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.api_keys (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    client_id character varying(20) NOT NULL,
    secret character varying(20) NOT NULL,
    generation_date_time timestamp without time zone NOT NULL
);


--
-- Name: api_keys_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.api_keys_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: api_keys_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.api_keys_id_seq OWNED BY public.api_keys.id;


--
-- Name: autoexec_sensor_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.autoexec_sensor_settings (
    id bigint NOT NULL,
    glider_id bigint NOT NULL,
    sensor_type_id bigint NOT NULL,
    sensor_value double precision NOT NULL,
    date_time_of_creation timestamp without time zone NOT NULL,
    date_time_of_last_update timestamp without time zone NOT NULL
);


--
-- Name: autoexec_sensor_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.autoexec_sensor_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: autoexec_sensor_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.autoexec_sensor_settings_id_seq OWNED BY public.autoexec_sensor_settings.id;


--
-- Name: core_service_offline_alerts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.core_service_offline_alerts (
    id bigint NOT NULL,
    cleared boolean NOT NULL,
    cleared_date_time timestamp without time zone,
    creation_date_time timestamp without time zone NOT NULL,
    core_service_name character varying(255) NOT NULL
);


--
-- Name: core_service_offline_alerts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.core_service_offline_alerts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: core_service_offline_alerts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.core_service_offline_alerts_id_seq OWNED BY public.core_service_offline_alerts.id;


--
-- Name: dashboard_group_selection_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.dashboard_group_selection_settings (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    group_id bigint NOT NULL,
    selected boolean NOT NULL
);


--
-- Name: dashboard_group_selection_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.dashboard_group_selection_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: dashboard_group_selection_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.dashboard_group_selection_settings_id_seq OWNED BY public.dashboard_group_selection_settings.id;


--
-- Name: data_transmission_plan_rules; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.data_transmission_plan_rules (
    id bigint NOT NULL,
    sensor_type_id bigint NOT NULL,
    "interval" integer NOT NULL,
    sampling_state_bit_field integer NOT NULL,
    capture_on_all_half_yos boolean NOT NULL,
    num_half_yos integer,
    nth_yo_to_sample integer NOT NULL,
    data_transmission_plan_id bigint NOT NULL
);


--
-- Name: data_transmission_plan_rules_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.data_transmission_plan_rules_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: data_transmission_plan_rules_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.data_transmission_plan_rules_id_seq OWNED BY public.data_transmission_plan_rules.id;


--
-- Name: data_transmission_plans; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.data_transmission_plans (
    id bigint NOT NULL,
    name character varying(255) NOT NULL,
    created_by_username character varying(255) NOT NULL,
    last_modified_by_username character varying(255),
    creation_date_time timestamp without time zone NOT NULL,
    modification_date_time timestamp without time zone,
    group_id bigint NOT NULL,
    locked boolean NOT NULL,
    locked_by_username character varying(255),
    date_time_of_lock timestamp without time zone
);


--
-- Name: data_transmission_plans_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.data_transmission_plans_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: data_transmission_plans_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.data_transmission_plans_id_seq OWNED BY public.data_transmission_plans.id;


--
-- Name: default_map_tile_layer_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.default_map_tile_layer_settings (
    id bigint NOT NULL,
    attribution character varying(255) NOT NULL,
    name character varying(255) NOT NULL,
    tms boolean NOT NULL,
    url_template character varying(255) NOT NULL
);


--
-- Name: default_map_tile_layer_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.default_map_tile_layer_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: default_map_tile_layer_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.default_map_tile_layer_settings_id_seq OWNED BY public.default_map_tile_layer_settings.id;


--
-- Name: default_script_group_assignments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.default_script_group_assignments (
    id bigint NOT NULL,
    group_id bigint NOT NULL,
    script_name character varying(255),
    script_type character varying(255),
    date_time_of_last_update timestamp without time zone NOT NULL,
    last_updated_by_username character varying(255) NOT NULL
);


--
-- Name: default_script_group_assignments_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.default_script_group_assignments_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: default_script_group_assignments_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.default_script_group_assignments_id_seq OWNED BY public.default_script_group_assignments.id;


--
-- Name: default_wms_layer_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.default_wms_layer_settings (
    id bigint NOT NULL,
    attribution character varying(255) NOT NULL,
    layers character varying(255) NOT NULL,
    name character varying(255) NOT NULL,
    transparent boolean NOT NULL,
    opacity double precision NOT NULL,
    url character varying(255) NOT NULL,
    wms_version character varying(255) NOT NULL,
    format_id bigint
);


--
-- Name: default_wms_layer_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.default_wms_layer_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: default_wms_layer_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.default_wms_layer_settings_id_seq OWNED BY public.default_wms_layer_settings.id;


--
-- Name: dep_miss_plan_fingerprints; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.dep_miss_plan_fingerprints (
    id bigint NOT NULL,
    deployment_id bigint NOT NULL,
    tens_place_file_num smallint NOT NULL,
    mission_file_name character varying(8) NOT NULL,
    waypoint_plan_fingerprint character(32) NOT NULL,
    no_comms_spr_fingerprint character(32) NOT NULL,
    yo_plan_fingerprint character(32) NOT NULL,
    mission_sensor_plan_fingerprint character(32) NOT NULL,
    abort_plan_fingerprint character(32) NOT NULL,
    creation_date_time timestamp without time zone NOT NULL,
    modification_date_time timestamp without time zone
);


--
-- Name: dep_miss_plan_fingerprints_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.dep_miss_plan_fingerprints_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: dep_miss_plan_fingerprints_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.dep_miss_plan_fingerprints_id_seq OWNED BY public.dep_miss_plan_fingerprints.id;


--
-- Name: deployment_log_notes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.deployment_log_notes (
    id bigint NOT NULL,
    creation_date_time timestamp without time zone,
    modification_date_time timestamp without time zone,
    user_log_note_text character varying(800) NOT NULL,
    author_username character varying(255),
    deployment_id bigint
);


--
-- Name: deployment_log_notes_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.deployment_log_notes_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: deployment_log_notes_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.deployment_log_notes_id_seq OWNED BY public.deployment_log_notes.id;


--
-- Name: deployment_specific_ordered_sensor_types; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.deployment_specific_ordered_sensor_types (
    id bigint NOT NULL,
    sensor_type_id bigint NOT NULL,
    user_id bigint NOT NULL,
    deployment_id bigint NOT NULL,
    order_num bigint NOT NULL
);


--
-- Name: deployment_specific_ordered_sensor_types_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.deployment_specific_ordered_sensor_types_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: deployment_specific_ordered_sensor_types_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.deployment_specific_ordered_sensor_types_id_seq OWNED BY public.deployment_specific_ordered_sensor_types.id;


--
-- Name: deployment_surface_sensor_types; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.deployment_surface_sensor_types (
    id bigint NOT NULL,
    deployment_id bigint NOT NULL,
    surface_sensor_type_id bigint NOT NULL
);


--
-- Name: deployment_surface_sensor_types_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.deployment_surface_sensor_types_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: deployment_surface_sensor_types_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.deployment_surface_sensor_types_id_seq OWNED BY public.deployment_surface_sensor_types.id;


--
-- Name: depth_averaged_current_vectors; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.depth_averaged_current_vectors (
    id bigint NOT NULL,
    surface_event_id bigint NOT NULL,
    water_vx_surface_sensor_sample_id bigint NOT NULL,
    water_vy_surface_sensor_sample_id bigint NOT NULL,
    water_speed double precision NOT NULL,
    water_direction double precision NOT NULL,
    water_vy_begin_lat double precision NOT NULL,
    water_vx_begin_lon double precision NOT NULL,
    applicable_time timestamp without time zone NOT NULL
);


--
-- Name: depth_averaged_current_vectors_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.depth_averaged_current_vectors_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: depth_averaged_current_vectors_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.depth_averaged_current_vectors_id_seq OWNED BY public.depth_averaged_current_vectors.id;


--
-- Name: disk_space_low_alerts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.disk_space_low_alerts (
    id bigint NOT NULL,
    cleared boolean NOT NULL,
    cleared_date_time timestamp without time zone,
    creation_date_time timestamp without time zone NOT NULL,
    base_directory_name character varying(255) NOT NULL,
    percent_used bigint NOT NULL,
    size bigint NOT NULL,
    used bigint NOT NULL,
    available bigint NOT NULL
);


--
-- Name: disk_space_low_alerts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.disk_space_low_alerts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: disk_space_low_alerts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.disk_space_low_alerts_id_seq OWNED BY public.disk_space_low_alerts.id;


--
-- Name: dock_server_connections; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.dock_server_connections (
    id bigint NOT NULL,
    active boolean NOT NULL,
    end_date_time timestamp without time zone,
    log_file_path character varying(255) NOT NULL,
    start_date_time timestamp without time zone NOT NULL,
    type character varying(255) NOT NULL,
    dock_server_port_id bigint,
    deployment_id bigint,
    log_file_contents bytea
);


--
-- Name: dock_server_connections_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.dock_server_connections_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: dock_server_connections_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.dock_server_connections_id_seq OWNED BY public.dock_server_connections.id;


--
-- Name: dock_server_ports; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.dock_server_ports (
    id bigint NOT NULL,
    port_name character varying(255) NOT NULL,
    enabled boolean NOT NULL,
    comms_type character varying(255) NOT NULL
);


--
-- Name: dock_server_ports_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.dock_server_ports_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: dock_server_ports_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.dock_server_ports_id_seq OWNED BY public.dock_server_ports.id;


--
-- Name: dss_fps_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.dss_fps_records (
    id bigint NOT NULL,
    message character varying(255) NOT NULL,
    number_of_files_to_process bigint NOT NULL,
    date_time_of_last_update timestamp without time zone NOT NULL,
    group_id bigint NOT NULL
);


--
-- Name: dss_fps_records_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.dss_fps_records_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: dss_fps_records_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.dss_fps_records_id_seq OWNED BY public.dss_fps_records.id;


--
-- Name: fli_dtpr_fingerprints; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.fli_dtpr_fingerprints (
    id bigint NOT NULL,
    dmp_fingerprint_record_id bigint NOT NULL,
    fingerprint character(32) NOT NULL,
    sensor_type_id bigint NOT NULL,
    creation_date_time timestamp without time zone NOT NULL
);


--
-- Name: fli_dtpr_fingerprints_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.fli_dtpr_fingerprints_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: fli_dtpr_fingerprints_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.fli_dtpr_fingerprints_id_seq OWNED BY public.fli_dtpr_fingerprints.id;


--
-- Name: geofence_points; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.geofence_points (
    id bigint NOT NULL,
    waypoint_plan_id bigint NOT NULL,
    lat double precision NOT NULL,
    lon double precision NOT NULL,
    order_num bigint NOT NULL
);


--
-- Name: geofence_points_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.geofence_points_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: geofence_points_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.geofence_points_id_seq OWNED BY public.geofence_points.id;


--
-- Name: gl_scr_pause_to_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.gl_scr_pause_to_settings (
    id bigint NOT NULL,
    glider_id bigint NOT NULL,
    last_modified_by_username character varying(255) NOT NULL,
    date_time_of_last_modification timestamp without time zone NOT NULL,
    pause_timeout_in_mins integer NOT NULL
);


--
-- Name: gl_scr_pause_to_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.gl_scr_pause_to_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: gl_scr_pause_to_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.gl_scr_pause_to_settings_id_seq OWNED BY public.gl_scr_pause_to_settings.id;


--
-- Name: glider_dep_audit_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.glider_dep_audit_events (
    id bigint NOT NULL,
    deployment_id bigint NOT NULL,
    date_time timestamp without time zone NOT NULL,
    audit_text character varying(1024) NOT NULL,
    user_name character varying(255),
    gps_date_time timestamp without time zone,
    gps_valid boolean,
    gps_invalid_reason character varying(255),
    gps_lat double precision,
    gps_lon double precision,
    active_mission_long_name character varying(255),
    active_mission_short_name character varying(255)
);


--
-- Name: glider_dep_audit_events_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.glider_dep_audit_events_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: glider_dep_audit_events_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.glider_dep_audit_events_id_seq OWNED BY public.glider_dep_audit_events.id;


--
-- Name: glider_deployments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.glider_deployments (
    id bigint NOT NULL,
    state character varying(255) NOT NULL,
    current_script_name character varying(255),
    current_script_type character varying(255),
    current_script_state character varying(255),
    current_script_running boolean NOT NULL,
    date_time_of_creation timestamp without time zone NOT NULL,
    date_time_of_last_update timestamp without time zone NOT NULL,
    end_date_time timestamp without time zone,
    gps_dead_reckoning_date_time timestamp without time zone,
    gps_dead_reckoning_lat double precision,
    gps_dead_reckoning_lon double precision,
    gps_invalid_date_time timestamp without time zone,
    gps_invalid_lat double precision,
    gps_invalid_lon double precision,
    gps_too_far_date_time timestamp without time zone,
    gps_too_far_lat double precision,
    gps_too_far_lon double precision,
    gps_valid_date_time timestamp without time zone,
    gps_valid_lat double precision,
    gps_valid_lon double precision,
    name character varying(255) NOT NULL,
    next_waypoint_bearing_in_deg double precision,
    next_waypoint_lat double precision,
    next_waypoint_lon double precision,
    next_waypoint_range_inm double precision,
    next_waypoint_date_time timestamp without time zone,
    start_date_time timestamp without time zone NOT NULL,
    tag character varying(255),
    glider_id bigint,
    project_id bigint,
    total_distance_traveled_in_km double precision NOT NULL,
    archive_file_name character varying(255),
    time_ma_files_last_read timestamp without time zone
);


--
-- Name: glider_deployments_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.glider_deployments_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: glider_deployments_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.glider_deployments_id_seq OWNED BY public.glider_deployments.id;


--
-- Name: glider_dialogs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.glider_dialogs (
    id bigint NOT NULL,
    dock_server_connection_id bigint NOT NULL,
    file_contents bytea
);


--
-- Name: glider_dialogs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.glider_dialogs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: glider_dialogs_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.glider_dialogs_id_seq OWNED BY public.glider_dialogs.id;


--
-- Name: glider_enabled_proglets; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.glider_enabled_proglets (
    id bigint NOT NULL,
    glider_id bigint NOT NULL,
    proglet_name character varying(255) NOT NULL,
    start_sensor_type_id bigint NOT NULL,
    date_time_of_save timestamp without time zone NOT NULL
);


--
-- Name: glider_enabled_proglets_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.glider_enabled_proglets_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: glider_enabled_proglets_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.glider_enabled_proglets_id_seq OWNED BY public.glider_enabled_proglets.id;


--
-- Name: glider_event_user_subscriptions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.glider_event_user_subscriptions (
    id bigint NOT NULL,
    glider_id bigint NOT NULL,
    user_id bigint NOT NULL,
    creation_date_time timestamp without time zone NOT NULL,
    subscription_type character varying(255) NOT NULL,
    email_address character varying(255) NOT NULL
);


--
-- Name: glider_event_user_subscriptions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.glider_event_user_subscriptions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: glider_event_user_subscriptions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.glider_event_user_subscriptions_id_seq OWNED BY public.glider_event_user_subscriptions.id;


--
-- Name: glider_file_uploads; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.glider_file_uploads (
    id bigint NOT NULL,
    glider_id bigint NOT NULL,
    uploaded_by_username character varying(255) NOT NULL,
    date_time_of_upload timestamp without time zone NOT NULL,
    file_name character varying(255) NOT NULL,
    folder character varying(255) NOT NULL
);


--
-- Name: glider_file_uploads_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.glider_file_uploads_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: glider_file_uploads_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.glider_file_uploads_id_seq OWNED BY public.glider_file_uploads.id;


--
-- Name: glider_installed_devices; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.glider_installed_devices (
    id bigint NOT NULL,
    glider_id bigint NOT NULL,
    device_name character varying(255) NOT NULL,
    date_time_of_save timestamp without time zone NOT NULL
);


--
-- Name: glider_installed_devices_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.glider_installed_devices_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: glider_installed_devices_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.glider_installed_devices_id_seq OWNED BY public.glider_installed_devices.id;


--
-- Name: glider_missed_connection_alerts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.glider_missed_connection_alerts (
    id bigint NOT NULL,
    acknowledged boolean NOT NULL,
    acknowledgement_date_time timestamp without time zone,
    creation_date_time timestamp without time zone NOT NULL,
    type character varying(255) NOT NULL,
    acknowledged_by_username character varying(255),
    prior_dock_server_connection_id bigint NOT NULL
);


--
-- Name: glider_missed_connection_alerts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.glider_missed_connection_alerts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: glider_missed_connection_alerts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.glider_missed_connection_alerts_id_seq OWNED BY public.glider_missed_connection_alerts.id;


--
-- Name: glider_outside_geofence_alerts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.glider_outside_geofence_alerts (
    id bigint NOT NULL,
    acknowledged boolean NOT NULL,
    acknowledgement_date_time timestamp without time zone,
    creation_date_time timestamp without time zone NOT NULL,
    type character varying(255) NOT NULL,
    acknowledged_by_username character varying(255),
    glider_deployment_id bigint NOT NULL,
    time_of_detection timestamp without time zone NOT NULL,
    lat double precision,
    lon double precision
);


--
-- Name: glider_outside_geofence_alerts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.glider_outside_geofence_alerts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: glider_outside_geofence_alerts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.glider_outside_geofence_alerts_id_seq OWNED BY public.glider_outside_geofence_alerts.id;


--
-- Name: glider_science_data_plot_generation_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.glider_science_data_plot_generation_records (
    id bigint NOT NULL,
    date_time_of_last_generation timestamp without time zone NOT NULL,
    glider_id bigint NOT NULL
);


--
-- Name: glider_science_data_plot_generation_records_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.glider_science_data_plot_generation_records_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: glider_science_data_plot_generation_records_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.glider_science_data_plot_generation_records_id_seq OWNED BY public.glider_science_data_plot_generation_records.id;


--
-- Name: glider_science_data_plot_generation_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.glider_science_data_plot_generation_settings (
    id bigint NOT NULL,
    period_of_generation character varying(255) NOT NULL,
    date_time_last_set timestamp without time zone NOT NULL,
    last_set_by character varying(255) NOT NULL,
    glider_id bigint NOT NULL,
    start_time time without time zone NOT NULL,
    weekly_day_of_the_week character varying(255)
);


--
-- Name: glider_science_data_plot_generation_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.glider_science_data_plot_generation_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: glider_science_data_plot_generation_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.glider_science_data_plot_generation_settings_id_seq OWNED BY public.glider_science_data_plot_generation_settings.id;


--
-- Name: glider_script_assignments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.glider_script_assignments (
    id bigint NOT NULL,
    glider_id bigint NOT NULL,
    last_modified_by_username character varying(255) NOT NULL,
    date_time_of_last_modification timestamp without time zone NOT NULL,
    script_name character varying(255),
    script_type character varying(255),
    script_state character varying(255),
    paused boolean NOT NULL,
    date_time_of_pause timestamp without time zone
);


--
-- Name: glider_script_assignments_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.glider_script_assignments_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: glider_script_assignments_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.glider_script_assignments_id_seq OWNED BY public.glider_script_assignments.id;


--
-- Name: glider_specific_surface_sensor_threshold_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.glider_specific_surface_sensor_threshold_settings (
    id bigint NOT NULL,
    creation_date_time timestamp without time zone,
    max_value double precision,
    min_value double precision,
    modification_date_time timestamp without time zone,
    created_by_username character varying(255),
    glider_id bigint,
    last_modified_by_username character varying(255),
    surface_sensor_type_id bigint
);


--
-- Name: glider_specific_surface_sensor_threshold_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.glider_specific_surface_sensor_threshold_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: glider_specific_surface_sensor_threshold_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.glider_specific_surface_sensor_threshold_settings_id_seq OWNED BY public.glider_specific_surface_sensor_threshold_settings.id;


--
-- Name: glider_started_initial_mission_alerts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.glider_started_initial_mission_alerts (
    id bigint NOT NULL,
    acknowledged boolean NOT NULL,
    acknowledgement_date_time timestamp without time zone,
    creation_date_time timestamp without time zone NOT NULL,
    type character varying(255) NOT NULL,
    acknowledged_by_username character varying(255),
    glider_deployment_id bigint NOT NULL,
    mission_start_date_time timestamp without time zone NOT NULL
);


--
-- Name: glider_started_initial_mission_alerts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.glider_started_initial_mission_alerts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: glider_started_initial_mission_alerts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.glider_started_initial_mission_alerts_id_seq OWNED BY public.glider_started_initial_mission_alerts.id;


--
-- Name: glider_started_last_gasp_mission_alerts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.glider_started_last_gasp_mission_alerts (
    id bigint NOT NULL,
    acknowledged boolean NOT NULL,
    acknowledgement_date_time timestamp without time zone,
    creation_date_time timestamp without time zone NOT NULL,
    type character varying(255) NOT NULL,
    acknowledged_by_username character varying(255),
    glider_deployment_id bigint NOT NULL,
    mission_start_date_time timestamp without time zone NOT NULL
);


--
-- Name: glider_started_last_gasp_mission_alerts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.glider_started_last_gasp_mission_alerts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: glider_started_last_gasp_mission_alerts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.glider_started_last_gasp_mission_alerts_id_seq OWNED BY public.glider_started_last_gasp_mission_alerts.id;


--
-- Name: glider_states; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.glider_states (
    id bigint NOT NULL,
    state character varying(255) NOT NULL,
    state_change_date_time timestamp without time zone NOT NULL,
    glider_id bigint NOT NULL
);


--
-- Name: glider_states_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.glider_states_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: glider_states_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.glider_states_id_seq OWNED BY public.glider_states.id;


--
-- Name: glider_terminal_command_history_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.glider_terminal_command_history_settings (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    human_user_cmds_only boolean NOT NULL
);


--
-- Name: glider_terminal_command_history_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.glider_terminal_command_history_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: glider_terminal_command_history_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.glider_terminal_command_history_settings_id_seq OWNED BY public.glider_terminal_command_history_settings.id;


--
-- Name: gliders; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.gliders (
    id bigint NOT NULL,
    name character varying(255) NOT NULL,
    group_id bigint NOT NULL
);


--
-- Name: gliders_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.gliders_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: gliders_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.gliders_id_seq OWNED BY public.gliders.id;


--
-- Name: group_specific_surface_sensor_threshold_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.group_specific_surface_sensor_threshold_settings (
    id bigint NOT NULL,
    creation_date_time timestamp without time zone,
    max_value double precision,
    min_value double precision,
    modification_date_time timestamp without time zone,
    created_by_username character varying(255),
    group_id bigint NOT NULL,
    last_modified_by_username character varying(255),
    surface_sensor_type_id bigint
);


--
-- Name: group_specific_surface_sensor_threshold_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.group_specific_surface_sensor_threshold_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: group_specific_surface_sensor_threshold_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.group_specific_surface_sensor_threshold_settings_id_seq OWNED BY public.group_specific_surface_sensor_threshold_settings.id;


--
-- Name: groups; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.groups (
    id bigint NOT NULL,
    group_name character varying(255) NOT NULL
);


--
-- Name: groups_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.groups_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: groups_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.groups_id_seq OWNED BY public.groups.id;


--
-- Name: hide_unselected_deployments_on_map_selection_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.hide_unselected_deployments_on_map_selection_settings (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    selected boolean NOT NULL
);


--
-- Name: hide_unselected_deployments_on_map_selection_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.hide_unselected_deployments_on_map_selection_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: hide_unselected_deployments_on_map_selection_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.hide_unselected_deployments_on_map_selection_settings_id_seq OWNED BY public.hide_unselected_deployments_on_map_selection_settings.id;


--
-- Name: kmz_access_tokens; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.kmz_access_tokens (
    id bigint NOT NULL,
    access_token character varying(20) NOT NULL,
    generation_date_time timestamp without time zone NOT NULL,
    user_id bigint NOT NULL
);


--
-- Name: kmz_access_tokens_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.kmz_access_tokens_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: kmz_access_tokens_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.kmz_access_tokens_id_seq OWNED BY public.kmz_access_tokens.id;


--
-- Name: last_x_days_ad_me_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.last_x_days_ad_me_settings (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    last_x_days integer NOT NULL
);


--
-- Name: last_x_days_ad_me_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.last_x_days_ad_me_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: last_x_days_ad_me_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.last_x_days_ad_me_settings_id_seq OWNED BY public.last_x_days_ad_me_settings.id;


--
-- Name: last_x_days_dashboard_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.last_x_days_dashboard_settings (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    last_x_days integer NOT NULL
);


--
-- Name: last_x_days_dashboard_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.last_x_days_dashboard_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: last_x_days_dashboard_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.last_x_days_dashboard_settings_id_seq OWNED BY public.last_x_days_dashboard_settings.id;


--
-- Name: lts_sensor_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.lts_sensor_settings (
    id bigint NOT NULL,
    glider_id bigint NOT NULL,
    sensor_type_id bigint NOT NULL,
    sensor_value double precision NOT NULL,
    date_time_of_creation timestamp without time zone NOT NULL,
    date_time_of_last_update timestamp without time zone NOT NULL
);


--
-- Name: lts_sensor_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.lts_sensor_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: lts_sensor_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.lts_sensor_settings_id_seq OWNED BY public.lts_sensor_settings.id;


--
-- Name: masterdata_import_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.masterdata_import_records (
    id bigint NOT NULL,
    import_date_time timestamp without time zone NOT NULL,
    serial_number bigint NOT NULL
);


--
-- Name: masterdata_import_records_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.masterdata_import_records_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: masterdata_import_records_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.masterdata_import_records_id_seq OWNED BY public.masterdata_import_records.id;


--
-- Name: max_hours_between_callins_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.max_hours_between_callins_settings (
    id bigint NOT NULL,
    enabled boolean NOT NULL,
    num_hours double precision NOT NULL,
    date_time_last_set timestamp without time zone NOT NULL,
    last_set_by character varying(255) NOT NULL,
    deployment_id bigint NOT NULL
);


--
-- Name: max_hours_between_callins_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.max_hours_between_callins_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: max_hours_between_callins_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.max_hours_between_callins_settings_id_seq OWNED BY public.max_hours_between_callins_settings.id;


--
-- Name: missing_cache_file_alerts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.missing_cache_file_alerts (
    id bigint NOT NULL,
    cleared boolean NOT NULL,
    cleared_date_time timestamp without time zone,
    creation_date_time timestamp without time zone NOT NULL,
    cache_file_name character varying(255) NOT NULL,
    group_id bigint NOT NULL
);


--
-- Name: missing_cache_file_alerts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.missing_cache_file_alerts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: missing_cache_file_alerts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.missing_cache_file_alerts_id_seq OWNED BY public.missing_cache_file_alerts.id;


--
-- Name: mission_execution_abort_alerts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.mission_execution_abort_alerts (
    id bigint NOT NULL,
    acknowledged boolean NOT NULL,
    acknowledgement_date_time timestamp without time zone,
    creation_date_time timestamp without time zone NOT NULL,
    type character varying(255) NOT NULL,
    acknowledged_by_username character varying(255),
    mission_execution_segment_id bigint NOT NULL,
    abort_cause character varying(255) NOT NULL,
    abort_details character varying(255) NOT NULL,
    abort_date_time timestamp without time zone NOT NULL
);


--
-- Name: mission_execution_abort_alerts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.mission_execution_abort_alerts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: mission_execution_abort_alerts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.mission_execution_abort_alerts_id_seq OWNED BY public.mission_execution_abort_alerts.id;


--
-- Name: mission_execution_segments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.mission_execution_segments (
    id bigint NOT NULL,
    first boolean NOT NULL,
    last_reported_date_time timestamp without time zone NOT NULL,
    mission_number_long_name character varying(255) NOT NULL,
    mission_number_short_name character varying(255) NOT NULL,
    start_date_time timestamp without time zone NOT NULL,
    mission_execution_id bigint,
    abort boolean NOT NULL
);


--
-- Name: mission_execution_segments_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.mission_execution_segments_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: mission_execution_segments_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.mission_execution_segments_id_seq OWNED BY public.mission_execution_segments.id;


--
-- Name: mission_executions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.mission_executions (
    id bigint NOT NULL,
    complete boolean NOT NULL,
    end_date_time timestamp without time zone,
    end_status integer,
    last_reported_date_time timestamp without time zone NOT NULL,
    mission_name character varying(255) NOT NULL,
    mission_time bigint NOT NULL,
    start_date_time timestamp without time zone NOT NULL,
    deployment_id bigint
);


--
-- Name: mission_executions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.mission_executions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: mission_executions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.mission_executions_id_seq OWNED BY public.mission_executions.id;


--
-- Name: mission_plan_assignments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.mission_plan_assignments (
    id bigint NOT NULL,
    deployment_id bigint NOT NULL,
    mission_plan_id bigint NOT NULL,
    created_by_username character varying(255) NOT NULL,
    last_modified_by_username character varying(255),
    creation_date_time timestamp without time zone NOT NULL,
    modification_date_time timestamp without time zone,
    files_deployed boolean NOT NULL,
    deployment_by_username character varying(255),
    date_time_of_file_deployment timestamp without time zone,
    used_mission_file_id bigint
);


--
-- Name: mission_plan_assignments_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.mission_plan_assignments_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: mission_plan_assignments_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.mission_plan_assignments_id_seq OWNED BY public.mission_plan_assignments.id;


--
-- Name: mission_plans; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.mission_plans (
    id bigint NOT NULL,
    name character varying(255) NOT NULL,
    created_by_username character varying(255) NOT NULL,
    last_modified_by_username character varying(255),
    creation_date_time timestamp without time zone NOT NULL,
    modification_date_time timestamp without time zone,
    group_id bigint NOT NULL,
    waypoint_plan_id bigint,
    surface_plan_id bigint,
    yo_plan_id bigint,
    sampling_plan_id bigint,
    mission_sensor_plan_id bigint,
    abort_plan_id bigint,
    data_transmission_plan_id bigint,
    locked boolean NOT NULL,
    locked_by_username character varying(255),
    date_time_of_lock timestamp without time zone
);


--
-- Name: mission_plans_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.mission_plans_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: mission_plans_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.mission_plans_id_seq OWNED BY public.mission_plans.id;


--
-- Name: mission_sensor_plans; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.mission_sensor_plans (
    id bigint NOT NULL,
    name character varying(255) NOT NULL,
    created_by_username character varying(255) NOT NULL,
    last_modified_by_username character varying(255),
    creation_date_time timestamp without time zone NOT NULL,
    modification_date_time timestamp without time zone,
    group_id bigint NOT NULL,
    locked boolean NOT NULL,
    locked_by_username character varying(255),
    date_time_of_lock timestamp without time zone,
    low_power_mode_enabled boolean NOT NULL,
    low_power_mode_cycle_time integer,
    power_down_science_when_not_sampling boolean NOT NULL,
    num_secs_prior_to_inflection_to_pwr_sci integer,
    use_current_correction boolean NOT NULL,
    min_altimeter_depth real NOT NULL,
    flight_transmit_sensor_header_option character varying(255) NOT NULL,
    science_transmit_sensor_header_option character varying(255) NOT NULL
);


--
-- Name: mission_sensor_plans_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.mission_sensor_plans_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: mission_sensor_plans_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.mission_sensor_plans_id_seq OWNED BY public.mission_sensor_plans.id;


--
-- Name: modem_command_file_submissions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.modem_command_file_submissions (
    id bigint NOT NULL,
    modem_mooring_id bigint NOT NULL,
    cmd_file_contents bytea NOT NULL,
    submission_date_time timestamp without time zone NOT NULL,
    submitted_by_username character varying(255) NOT NULL
);


--
-- Name: modem_command_file_submissions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.modem_command_file_submissions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: modem_command_file_submissions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.modem_command_file_submissions_id_seq OWNED BY public.modem_command_file_submissions.id;


--
-- Name: modem_directive_audit_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.modem_directive_audit_records (
    id bigint NOT NULL,
    modem_mooring_id bigint NOT NULL,
    glider_id bigint,
    audit_event_type character varying(35) NOT NULL,
    date_time timestamp without time zone NOT NULL,
    username character varying(255)
);


--
-- Name: modem_directive_audit_records_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.modem_directive_audit_records_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: modem_directive_audit_records_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.modem_directive_audit_records_id_seq OWNED BY public.modem_directive_audit_records.id;


--
-- Name: modem_glider_data_sections; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.modem_glider_data_sections (
    id bigint NOT NULL,
    modem_mooring_id bigint NOT NULL,
    glider_id bigint NOT NULL,
    start_offset integer NOT NULL,
    end_offset integer NOT NULL,
    port integer NOT NULL,
    date_time timestamp without time zone NOT NULL,
    data bytea NOT NULL
);


--
-- Name: modem_glider_data_sections_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.modem_glider_data_sections_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: modem_glider_data_sections_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.modem_glider_data_sections_id_seq OWNED BY public.modem_glider_data_sections.id;


--
-- Name: modem_moorings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.modem_moorings (
    id bigint NOT NULL,
    name character varying(255) NOT NULL,
    node_id bigint NOT NULL,
    assigned_start_offset integer NOT NULL,
    registration_date_time timestamp without time zone NOT NULL,
    modification_date_time timestamp without time zone,
    registered_by_username character varying(255),
    last_modified_by_username character varying(255)
);


--
-- Name: modem_moorings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.modem_moorings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: modem_moorings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.modem_moorings_id_seq OWNED BY public.modem_moorings.id;


--
-- Name: modem_request_submissions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.modem_request_submissions (
    id bigint NOT NULL,
    modem_mooring_id bigint NOT NULL,
    glider_id bigint NOT NULL,
    submission_date_time timestamp without time zone NOT NULL,
    submitted_by_username character varying(255) NOT NULL
);


--
-- Name: modem_request_submissions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.modem_request_submissions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: modem_request_submissions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.modem_request_submissions_id_seq OWNED BY public.modem_request_submissions.id;


--
-- Name: no_comms_sprs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.no_comms_sprs (
    id bigint NOT NULL,
    surface_end_action character varying(255) NOT NULL,
    surface_plan_id bigint NOT NULL,
    num_secs integer NOT NULL
);


--
-- Name: no_comms_sprs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.no_comms_sprs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: no_comms_sprs_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.no_comms_sprs_id_seq OWNED BY public.no_comms_sprs.id;


--
-- Name: non_ud_plot_types; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.non_ud_plot_types (
    id bigint NOT NULL,
    plot_name character varying(255) NOT NULL,
    contour_plot boolean NOT NULL,
    no_modify_no_delete boolean NOT NULL
);


--
-- Name: non_ud_plot_types_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.non_ud_plot_types_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: non_ud_plot_types_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.non_ud_plot_types_id_seq OWNED BY public.non_ud_plot_types.id;


--
-- Name: non_ud_pt_dvds; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.non_ud_pt_dvds (
    id bigint NOT NULL,
    sensor_type_id bigint NOT NULL,
    use_gradient boolean NOT NULL,
    color_name character varying(255),
    color_sensor_type_id bigint NOT NULL,
    non_ud_pt_id bigint NOT NULL
);


--
-- Name: non_ud_pt_dvds_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.non_ud_pt_dvds_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: non_ud_pt_dvds_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.non_ud_pt_dvds_id_seq OWNED BY public.non_ud_pt_dvds.id;


--
-- Name: non_ud_pt_y_axes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.non_ud_pt_y_axes (
    id bigint NOT NULL,
    data_direction character varying(255) NOT NULL,
    units character varying(255) NOT NULL,
    non_ud_pt_id bigint NOT NULL
);


--
-- Name: non_ud_pt_y_axes_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.non_ud_pt_y_axes_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: non_ud_pt_y_axes_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.non_ud_pt_y_axes_id_seq OWNED BY public.non_ud_pt_y_axes.id;


--
-- Name: out_of_band_abort_alerts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.out_of_band_abort_alerts (
    id bigint NOT NULL,
    acknowledged boolean NOT NULL,
    acknowledgement_date_time timestamp without time zone,
    creation_date_time timestamp without time zone NOT NULL,
    type character varying(255) NOT NULL,
    acknowledged_by_username character varying(255),
    glider_deployment_id bigint NOT NULL,
    abort_date_time timestamp without time zone NOT NULL
);


--
-- Name: out_of_band_abort_alerts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.out_of_band_abort_alerts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: out_of_band_abort_alerts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.out_of_band_abort_alerts_id_seq OWNED BY public.out_of_band_abort_alerts.id;


--
-- Name: planned_waypoint_fingerprints; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.planned_waypoint_fingerprints (
    id bigint NOT NULL,
    dmp_fingerprint_record_id bigint NOT NULL,
    fingerprint character(32) NOT NULL,
    waypoint_order_num bigint NOT NULL,
    creation_date_time timestamp without time zone NOT NULL
);


--
-- Name: planned_waypoint_fingerprints_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.planned_waypoint_fingerprints_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: planned_waypoint_fingerprints_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.planned_waypoint_fingerprints_id_seq OWNED BY public.planned_waypoint_fingerprints.id;


--
-- Name: planned_waypoints; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.planned_waypoints (
    id bigint NOT NULL,
    waypoint_plan_id bigint NOT NULL,
    lat double precision NOT NULL,
    lon double precision NOT NULL,
    waypoint_order_num bigint NOT NULL
);


--
-- Name: planned_waypoints_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.planned_waypoints_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: planned_waypoints_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.planned_waypoints_id_seq OWNED BY public.planned_waypoints.id;


--
-- Name: port_command_submissions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.port_command_submissions (
    id bigint NOT NULL,
    submission_date_time timestamp without time zone NOT NULL,
    command character varying(255) NOT NULL,
    dock_server_connection_id bigint NOT NULL,
    submission_type character varying(255) NOT NULL,
    submitter character varying(255),
    app_ds_script_type character varying(255),
    app_ds_script_name character varying(255)
);


--
-- Name: port_command_submissions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.port_command_submissions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: port_command_submissions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.port_command_submissions_id_seq OWNED BY public.port_command_submissions.id;


--
-- Name: pri_surface_plan_rule_fingerprints; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.pri_surface_plan_rule_fingerprints (
    id bigint NOT NULL,
    dmp_fingerprint_record_id bigint NOT NULL,
    fingerprint character(32) NOT NULL,
    priority integer NOT NULL,
    creation_date_time timestamp without time zone NOT NULL
);


--
-- Name: pri_surface_plan_rule_fingerprints_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.pri_surface_plan_rule_fingerprints_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: pri_surface_plan_rule_fingerprints_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.pri_surface_plan_rule_fingerprints_id_seq OWNED BY public.pri_surface_plan_rule_fingerprints.id;


--
-- Name: prioritizable_sprs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.prioritizable_sprs (
    id bigint NOT NULL,
    surface_end_action character varying(255) NOT NULL,
    surface_plan_id bigint NOT NULL,
    hit_waypoint_enabled boolean NOT NULL,
    every_secs_enabled boolean NOT NULL,
    every_secs_num_secs integer,
    at_utc_time_enabled boolean NOT NULL,
    utc_time timestamp without time zone,
    priority integer NOT NULL
);


--
-- Name: prioritizable_sprs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.prioritizable_sprs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: prioritizable_sprs_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.prioritizable_sprs_id_seq OWNED BY public.prioritizable_sprs.id;


--
-- Name: processed_sensor_data_files; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.processed_sensor_data_files (
    id bigint NOT NULL,
    glider_id bigint NOT NULL,
    on_disk_file_name character varying(255) NOT NULL,
    sensor_data_file_id bigint NOT NULL
);


--
-- Name: processed_sensor_data_files_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.processed_sensor_data_files_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: processed_sensor_data_files_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.processed_sensor_data_files_id_seq OWNED BY public.processed_sensor_data_files.id;


--
-- Name: progress_of_assigned_waypoint_plans; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.progress_of_assigned_waypoint_plans (
    id bigint NOT NULL,
    deployment_id bigint NOT NULL,
    waypoint_plan_id bigint NOT NULL,
    date_time_of_last_update timestamp without time zone NOT NULL,
    next_planned_waypoint_index bigint
);


--
-- Name: progress_of_assigned_waypoint_plans_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.progress_of_assigned_waypoint_plans_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: progress_of_assigned_waypoint_plans_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.progress_of_assigned_waypoint_plans_id_seq OWNED BY public.progress_of_assigned_waypoint_plans.id;


--
-- Name: project_selection_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.project_selection_settings (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    project_id bigint,
    selected boolean NOT NULL
);


--
-- Name: project_selection_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.project_selection_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: project_selection_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.project_selection_settings_id_seq OWNED BY public.project_selection_settings.id;


--
-- Name: projects; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.projects (
    id bigint NOT NULL,
    creation_date_time timestamp without time zone NOT NULL,
    description character varying(255),
    modification_date_time timestamp without time zone,
    name character varying(255) NOT NULL,
    created_by_username character varying(255),
    group_id bigint NOT NULL,
    last_modified_by_username character varying(255)
);


--
-- Name: projects_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.projects_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: projects_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.projects_id_seq OWNED BY public.projects.id;


--
-- Name: restricted_glider_access_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.restricted_glider_access_records (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    glider_id bigint NOT NULL
);


--
-- Name: restricted_glider_access_records_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.restricted_glider_access_records_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: restricted_glider_access_records_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.restricted_glider_access_records_id_seq OWNED BY public.restricted_glider_access_records.id;


--
-- Name: roles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.roles (
    role_id bigint NOT NULL,
    role_name character varying(255) NOT NULL
);


--
-- Name: roles_role_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.roles_role_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: roles_role_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.roles_role_id_seq OWNED BY public.roles.role_id;


--
-- Name: sampling_plan_rule_fingerprints; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sampling_plan_rule_fingerprints (
    id bigint NOT NULL,
    dmp_fingerprint_record_id bigint NOT NULL,
    fingerprint character(32) NOT NULL,
    sampling_sensor_type_id bigint NOT NULL,
    creation_date_time timestamp without time zone NOT NULL
);


--
-- Name: sampling_plan_rule_fingerprints_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sampling_plan_rule_fingerprints_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: sampling_plan_rule_fingerprints_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sampling_plan_rule_fingerprints_id_seq OWNED BY public.sampling_plan_rule_fingerprints.id;


--
-- Name: sampling_plan_rules; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sampling_plan_rules (
    id bigint NOT NULL,
    sampling_sensor_type_id bigint NOT NULL,
    sampling_state_bit_field integer NOT NULL,
    nth_yo_to_sample integer NOT NULL,
    skip_first_yo boolean NOT NULL,
    intersample_option character varying(255) NOT NULL,
    intersample_time integer,
    intersample_depth double precision,
    min_depth double precision NOT NULL,
    max_depth double precision NOT NULL,
    sampling_plan_id bigint NOT NULL
);


--
-- Name: sampling_plan_rules_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sampling_plan_rules_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: sampling_plan_rules_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sampling_plan_rules_id_seq OWNED BY public.sampling_plan_rules.id;


--
-- Name: sampling_plans; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sampling_plans (
    id bigint NOT NULL,
    name character varying(255) NOT NULL,
    created_by_username character varying(255) NOT NULL,
    last_modified_by_username character varying(255),
    creation_date_time timestamp without time zone NOT NULL,
    modification_date_time timestamp without time zone,
    group_id bigint NOT NULL,
    locked boolean NOT NULL,
    locked_by_username character varying(255),
    date_time_of_lock timestamp without time zone
);


--
-- Name: sampling_plans_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sampling_plans_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: sampling_plans_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sampling_plans_id_seq OWNED BY public.sampling_plans.id;


--
-- Name: sampling_sensor_types; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sampling_sensor_types (
    id bigint NOT NULL,
    name character varying(255) NOT NULL,
    value integer NOT NULL,
    start_sensor_type_id bigint NOT NULL
);


--
-- Name: sampling_sensor_types_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sampling_sensor_types_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: sampling_sensor_types_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sampling_sensor_types_id_seq OWNED BY public.sampling_sensor_types.id;


--
-- Name: sci_dtpr_fingerprints; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sci_dtpr_fingerprints (
    id bigint NOT NULL,
    dmp_fingerprint_record_id bigint NOT NULL,
    fingerprint character(32) NOT NULL,
    sensor_type_id bigint NOT NULL,
    creation_date_time timestamp without time zone NOT NULL
);


--
-- Name: sci_dtpr_fingerprints_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sci_dtpr_fingerprints_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: sci_dtpr_fingerprints_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sci_dtpr_fingerprints_id_seq OWNED BY public.sci_dtpr_fingerprints.id;


--
-- Name: script_file_uploads; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.script_file_uploads (
    id bigint NOT NULL,
    group_id bigint NOT NULL,
    uploaded_by_username character varying(255) NOT NULL,
    date_time_of_upload timestamp without time zone NOT NULL,
    file_name character varying(255) NOT NULL
);


--
-- Name: script_file_uploads_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.script_file_uploads_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: script_file_uploads_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.script_file_uploads_id_seq OWNED BY public.script_file_uploads.id;


--
-- Name: sensor_data_file_samples; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sensor_data_file_samples (
    id bigint NOT NULL,
    sensor_type_id bigint NOT NULL,
    sensor_value double precision NOT NULL,
    sensor_data_file_id bigint NOT NULL,
    glider_id bigint NOT NULL,
    "time" timestamp without time zone NOT NULL,
    dead_reckoning_lat double precision,
    dead_reckoning_lon double precision,
    gps_lat double precision,
    gps_lon double precision,
    interpolated_lat double precision,
    interpolated_lon double precision,
    depth double precision,
    interpolated_depth double precision
);


--
-- Name: sensor_data_file_samples_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sensor_data_file_samples_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: sensor_data_file_samples_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sensor_data_file_samples_id_seq OWNED BY public.sensor_data_file_samples.id;


--
-- Name: sensor_data_files; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sensor_data_files (
    id bigint NOT NULL,
    glider_id bigint NOT NULL,
    file_name character varying(255) NOT NULL,
    the_8x3_file_name character varying(8) NOT NULL,
    file_name_extension character varying(3) NOT NULL,
    mission_name character varying(255) NOT NULL,
    stored boolean NOT NULL,
    start_time timestamp without time zone,
    end_time timestamp without time zone
);


--
-- Name: sensor_data_files_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sensor_data_files_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: sensor_data_files_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sensor_data_files_id_seq OWNED BY public.sensor_data_files.id;


--
-- Name: sensor_sample_out_of_range_alerts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sensor_sample_out_of_range_alerts (
    id bigint NOT NULL,
    acknowledged boolean NOT NULL,
    acknowledgement_date_time timestamp without time zone,
    creation_date_time timestamp without time zone NOT NULL,
    type character varying(255) NOT NULL,
    acknowledged_by_username character varying(255),
    surface_sensor_sample_id bigint NOT NULL
);


--
-- Name: sensor_sample_out_of_range_alerts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sensor_sample_out_of_range_alerts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: sensor_sample_out_of_range_alerts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sensor_sample_out_of_range_alerts_id_seq OWNED BY public.sensor_sample_out_of_range_alerts.id;


--
-- Name: sensor_types; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sensor_types (
    id bigint NOT NULL,
    name character varying(255) NOT NULL,
    units character varying(255) NOT NULL,
    marked_for_deletion boolean NOT NULL
);


--
-- Name: sensor_types_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sensor_types_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: sensor_types_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sensor_types_id_seq OWNED BY public.sensor_types.id;


--
-- Name: shared_user_kmls; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.shared_user_kmls (
    id bigint NOT NULL,
    user_kml_id bigint NOT NULL,
    shared_to_user_id bigint NOT NULL
);


--
-- Name: shared_user_kmls_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.shared_user_kmls_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: shared_user_kmls_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.shared_user_kmls_id_seq OWNED BY public.shared_user_kmls.id;


--
-- Name: shared_user_markers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.shared_user_markers (
    id bigint NOT NULL,
    user_marker_id bigint NOT NULL,
    shared_to_user_id bigint NOT NULL
);


--
-- Name: shared_user_markers_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.shared_user_markers_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: shared_user_markers_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.shared_user_markers_id_seq OWNED BY public.shared_user_markers.id;


--
-- Name: show_depth_averaged_current_vectors_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.show_depth_averaged_current_vectors_settings (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    show_depth_averaged_current_vectors boolean NOT NULL
);


--
-- Name: show_depth_averaged_current_vectors_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.show_depth_averaged_current_vectors_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: show_depth_averaged_current_vectors_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.show_depth_averaged_current_vectors_settings_id_seq OWNED BY public.show_depth_averaged_current_vectors_settings.id;


--
-- Name: show_latest_glider_position_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.show_latest_glider_position_settings (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    show_latest_glider_position boolean NOT NULL
);


--
-- Name: show_latest_glider_position_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.show_latest_glider_position_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: show_latest_glider_position_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.show_latest_glider_position_settings_id_seq OWNED BY public.show_latest_glider_position_settings.id;


--
-- Name: show_main_menu_bar_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.show_main_menu_bar_settings (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    show boolean NOT NULL
);


--
-- Name: show_main_menu_bar_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.show_main_menu_bar_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: show_main_menu_bar_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.show_main_menu_bar_settings_id_seq OWNED BY public.show_main_menu_bar_settings.id;


--
-- Name: show_surface_movements_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.show_surface_movements_settings (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    selected boolean NOT NULL
);


--
-- Name: show_surface_movements_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.show_surface_movements_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: show_surface_movements_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.show_surface_movements_settings_id_seq OWNED BY public.show_surface_movements_settings.id;


--
-- Name: stock_mission_plan_install_status; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.stock_mission_plan_install_status (
    id bigint NOT NULL,
    installed boolean NOT NULL
);


--
-- Name: stock_mission_plan_install_status_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.stock_mission_plan_install_status_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: stock_mission_plan_install_status_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.stock_mission_plan_install_status_id_seq OWNED BY public.stock_mission_plan_install_status.id;


--
-- Name: surface_event_errors_alerts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.surface_event_errors_alerts (
    id bigint NOT NULL,
    acknowledged boolean NOT NULL,
    acknowledgement_date_time timestamp without time zone,
    creation_date_time timestamp without time zone NOT NULL,
    type character varying(255) NOT NULL,
    acknowledged_by_username character varying(255),
    surface_event_id bigint NOT NULL
);


--
-- Name: surface_event_errors_alerts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.surface_event_errors_alerts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: surface_event_errors_alerts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.surface_event_errors_alerts_id_seq OWNED BY public.surface_event_errors_alerts.id;


--
-- Name: surface_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.surface_events (
    id bigint NOT NULL,
    abort boolean NOT NULL,
    abort_date_time timestamp without time zone,
    gps_date_time timestamp without time zone NOT NULL,
    gps_invalid_reason character varying(255),
    gps_lat double precision NOT NULL,
    gps_lon double precision NOT NULL,
    gps_valid boolean NOT NULL,
    mission_errors bigint,
    mission_oddities bigint,
    mission_warnings bigint,
    next_waypoint_bearing_in_deg double precision,
    next_waypoint_lat double precision,
    next_waypoint_lon double precision,
    next_waypoint_range_inm double precision,
    reason character varying(255) NOT NULL,
    segment_errors bigint,
    segment_oddities bigint,
    segment_warnings bigint,
    more_details character varying(255),
    surface_date_time timestamp without time zone NOT NULL,
    time_of_last_update timestamp without time zone NOT NULL,
    total_errors bigint,
    total_oddities bigint,
    total_warnings bigint,
    dock_server_connection_id bigint NOT NULL,
    mission_execution_segment_id bigint
);


--
-- Name: surface_events_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.surface_events_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: surface_events_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.surface_events_id_seq OWNED BY public.surface_events.id;


--
-- Name: surface_movements; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.surface_movements (
    id bigint NOT NULL,
    gps_date_time timestamp without time zone NOT NULL,
    gps_invalid_reason character varying(255),
    gps_lat double precision NOT NULL,
    gps_lon double precision NOT NULL,
    gps_valid boolean NOT NULL,
    creation_date_time timestamp without time zone NOT NULL,
    dock_server_connection_id bigint NOT NULL
);


--
-- Name: surface_movements_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.surface_movements_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: surface_movements_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.surface_movements_id_seq OWNED BY public.surface_movements.id;


--
-- Name: surface_plans; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.surface_plans (
    id bigint NOT NULL,
    name character varying(255) NOT NULL,
    created_by_username character varying(255) NOT NULL,
    last_modified_by_username character varying(255),
    creation_date_time timestamp without time zone NOT NULL,
    modification_date_time timestamp without time zone,
    group_id bigint NOT NULL,
    locked boolean NOT NULL,
    locked_by_username character varying(255),
    date_time_of_lock timestamp without time zone
);


--
-- Name: surface_plans_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.surface_plans_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: surface_plans_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.surface_plans_id_seq OWNED BY public.surface_plans.id;


--
-- Name: surface_sensor_samples; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.surface_sensor_samples (
    id bigint NOT NULL,
    time_of_sample timestamp without time zone NOT NULL,
    value double precision NOT NULL,
    dock_server_connection_id bigint NOT NULL,
    surface_sensor_type_id bigint NOT NULL
);


--
-- Name: surface_sensor_samples_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.surface_sensor_samples_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: surface_sensor_samples_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.surface_sensor_samples_id_seq OWNED BY public.surface_sensor_samples.id;


--
-- Name: transmitted_glider_file_archives; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.transmitted_glider_file_archives (
    id bigint NOT NULL,
    glider_id bigint NOT NULL,
    uploaded_by_username character varying(255) NOT NULL,
    date_time_of_archive timestamp without time zone NOT NULL,
    original_file_name character varying(255) NOT NULL,
    archive_file_name character varying(255) NOT NULL
);


--
-- Name: transmitted_glider_file_archives_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.transmitted_glider_file_archives_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: transmitted_glider_file_archives_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.transmitted_glider_file_archives_id_seq OWNED BY public.transmitted_glider_file_archives.id;


--
-- Name: ud_plot_types; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ud_plot_types (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    plot_name character varying(255) NOT NULL,
    contour_plot boolean NOT NULL,
    no_modify_no_delete boolean NOT NULL
);


--
-- Name: ud_plot_types_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.ud_plot_types_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: ud_plot_types_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.ud_plot_types_id_seq OWNED BY public.ud_plot_types.id;


--
-- Name: ud_pt_dvds; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ud_pt_dvds (
    id bigint NOT NULL,
    sensor_type_id bigint NOT NULL,
    use_gradient boolean NOT NULL,
    color_name character varying(255),
    color_sensor_type_id bigint NOT NULL,
    ud_pt_id bigint NOT NULL
);


--
-- Name: ud_pt_dvds_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.ud_pt_dvds_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: ud_pt_dvds_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.ud_pt_dvds_id_seq OWNED BY public.ud_pt_dvds.id;


--
-- Name: ud_pt_y_axes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ud_pt_y_axes (
    id bigint NOT NULL,
    data_direction character varying(255) NOT NULL,
    units character varying(255) NOT NULL,
    ud_pt_id bigint NOT NULL
);


--
-- Name: ud_pt_y_axes_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.ud_pt_y_axes_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: ud_pt_y_axes_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.ud_pt_y_axes_id_seq OWNED BY public.ud_pt_y_axes.id;


--
-- Name: unprocessed_sensor_data_files; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.unprocessed_sensor_data_files (
    id bigint NOT NULL,
    file_name character varying(255) NOT NULL,
    glider_id bigint NOT NULL,
    mcfa_id bigint NOT NULL
);


--
-- Name: unprocessed_sensor_data_files_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.unprocessed_sensor_data_files_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: unprocessed_sensor_data_files_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.unprocessed_sensor_data_files_id_seq OWNED BY public.unprocessed_sensor_data_files.id;


--
-- Name: unseen_deployment_log_notes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.unseen_deployment_log_notes (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    deployment_log_note_id bigint NOT NULL
);


--
-- Name: unseen_deployment_log_notes_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.unseen_deployment_log_notes_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: unseen_deployment_log_notes_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.unseen_deployment_log_notes_id_seq OWNED BY public.unseen_deployment_log_notes.id;


--
-- Name: used_mission_files; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.used_mission_files (
    id bigint NOT NULL,
    glider_id bigint NOT NULL,
    tens_place_file_num smallint NOT NULL,
    mission_file_name character varying(8) NOT NULL,
    date_time_of_save timestamp without time zone NOT NULL
);


--
-- Name: used_mission_files_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.used_mission_files_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: used_mission_files_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.used_mission_files_id_seq OWNED BY public.used_mission_files.id;


--
-- Name: user_glider_sp_audio_ev_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_glider_sp_audio_ev_settings (
    id bigint NOT NULL,
    creation_date_time timestamp without time zone NOT NULL,
    modification_date_time timestamp without time zone,
    user_id bigint NOT NULL,
    enabled boolean NOT NULL,
    use_custom_audio boolean NOT NULL,
    aac_audio_file_contents bytea,
    ogg_audio_file_contents bytea,
    audio_event_type character varying(255) NOT NULL,
    glider_id bigint NOT NULL
);


--
-- Name: user_glider_sp_audio_ev_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.user_glider_sp_audio_ev_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: user_glider_sp_audio_ev_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.user_glider_sp_audio_ev_settings_id_seq OWNED BY public.user_glider_sp_audio_ev_settings.id;


--
-- Name: user_glider_terminal_time_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_glider_terminal_time_records (
    id bigint NOT NULL,
    glider_id bigint NOT NULL,
    user_id bigint NOT NULL,
    time_last_viewed timestamp without time zone NOT NULL
);


--
-- Name: user_glider_terminal_time_records_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.user_glider_terminal_time_records_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: user_glider_terminal_time_records_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.user_glider_terminal_time_records_id_seq OWNED BY public.user_glider_terminal_time_records.id;


--
-- Name: user_group_role_associations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_group_role_associations (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    group_id bigint NOT NULL,
    role_id bigint NOT NULL
);


--
-- Name: user_group_role_associations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.user_group_role_associations_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: user_group_role_associations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.user_group_role_associations_id_seq OWNED BY public.user_group_role_associations.id;


--
-- Name: user_group_sp_audio_ev_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_group_sp_audio_ev_settings (
    id bigint NOT NULL,
    creation_date_time timestamp without time zone NOT NULL,
    modification_date_time timestamp without time zone,
    user_id bigint NOT NULL,
    enabled boolean NOT NULL,
    use_custom_audio boolean NOT NULL,
    aac_audio_file_contents bytea,
    ogg_audio_file_contents bytea,
    audio_event_type character varying(255) NOT NULL,
    group_id bigint NOT NULL
);


--
-- Name: user_group_sp_audio_ev_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.user_group_sp_audio_ev_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: user_group_sp_audio_ev_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.user_group_sp_audio_ev_settings_id_seq OWNED BY public.user_group_sp_audio_ev_settings.id;


--
-- Name: user_kmls; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_kmls (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    name character varying(255) NOT NULL,
    kml_content bytea NOT NULL
);


--
-- Name: user_kmls_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.user_kmls_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: user_kmls_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.user_kmls_id_seq OWNED BY public.user_kmls.id;


--
-- Name: user_layer_style_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_layer_style_settings (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    layer_style character varying(10) NOT NULL
);


--
-- Name: user_layer_style_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.user_layer_style_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: user_layer_style_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.user_layer_style_settings_id_seq OWNED BY public.user_layer_style_settings.id;


--
-- Name: user_map_tile_layer_setting_share_offerings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_map_tile_layer_setting_share_offerings (
    id bigint NOT NULL,
    umtls_id bigint NOT NULL,
    shared_to_user_id bigint NOT NULL,
    creation_date_time timestamp without time zone NOT NULL
);


--
-- Name: user_map_tile_layer_setting_share_offerings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.user_map_tile_layer_setting_share_offerings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: user_map_tile_layer_setting_share_offerings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.user_map_tile_layer_setting_share_offerings_id_seq OWNED BY public.user_map_tile_layer_setting_share_offerings.id;


--
-- Name: user_map_tile_layer_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_map_tile_layer_settings (
    id bigint NOT NULL,
    attribution character varying(255) NOT NULL,
    name character varying(255) NOT NULL,
    tms boolean NOT NULL,
    url_template character varying(255) NOT NULL,
    mutatable boolean NOT NULL,
    selected boolean NOT NULL,
    use boolean NOT NULL,
    user_id bigint NOT NULL
);


--
-- Name: user_map_tile_layer_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.user_map_tile_layer_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: user_map_tile_layer_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.user_map_tile_layer_settings_id_seq OWNED BY public.user_map_tile_layer_settings.id;


--
-- Name: user_markers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_markers (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    name character varying(255) NOT NULL,
    lat double precision NOT NULL,
    lon double precision NOT NULL,
    use_default_marker_png boolean NOT NULL,
    marker_png bytea
);


--
-- Name: user_markers_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.user_markers_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: user_markers_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.user_markers_id_seq OWNED BY public.user_markers.id;


--
-- Name: user_sensor_plot_type_share_offerings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_sensor_plot_type_share_offerings (
    id bigint NOT NULL,
    udpt_id bigint NOT NULL,
    shared_to_user_id bigint NOT NULL,
    creation_date_time timestamp without time zone NOT NULL
);


--
-- Name: user_sensor_plot_type_share_offerings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.user_sensor_plot_type_share_offerings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: user_sensor_plot_type_share_offerings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.user_sensor_plot_type_share_offerings_id_seq OWNED BY public.user_sensor_plot_type_share_offerings.id;


--
-- Name: user_wms_layer_setting_share_offerings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_wms_layer_setting_share_offerings (
    id bigint NOT NULL,
    uwls_id bigint NOT NULL,
    shared_to_user_id bigint NOT NULL,
    creation_date_time timestamp without time zone NOT NULL
);


--
-- Name: user_wms_layer_setting_share_offerings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.user_wms_layer_setting_share_offerings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: user_wms_layer_setting_share_offerings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.user_wms_layer_setting_share_offerings_id_seq OWNED BY public.user_wms_layer_setting_share_offerings.id;


--
-- Name: user_wms_layer_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_wms_layer_settings (
    id bigint NOT NULL,
    attribution character varying(255) NOT NULL,
    layers character varying(255) NOT NULL,
    name character varying(255) NOT NULL,
    transparent boolean NOT NULL,
    opacity double precision NOT NULL,
    url character varying(255) NOT NULL,
    wms_version character varying(255) NOT NULL,
    mutatable boolean NOT NULL,
    selected boolean NOT NULL,
    order_num integer NOT NULL,
    use boolean NOT NULL,
    format_id bigint,
    user_id bigint NOT NULL
);


--
-- Name: user_wms_layer_settings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.user_wms_layer_settings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: user_wms_layer_settings_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.user_wms_layer_settings_id_seq OWNED BY public.user_wms_layer_settings.id;


--
-- Name: users; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.users (
    id bigint NOT NULL,
    date_of_account_creation timestamp without time zone NOT NULL,
    date_of_last_password_change timestamp without time zone NOT NULL,
    email character varying(255) NOT NULL,
    first_name character varying(255) NOT NULL,
    is_admin boolean NOT NULL,
    is_activated boolean NOT NULL,
    is_locked boolean NOT NULL,
    num_consecutive_failed_login_attempts integer NOT NULL,
    date_of_last_failed_login_attempt timestamp without time zone,
    date_of_last_successful_login timestamp without time zone,
    eula_acknowledged boolean NOT NULL,
    password_requires_change boolean NOT NULL,
    last_name character varying(255) NOT NULL,
    password character varying(255) NOT NULL,
    username character varying(255) NOT NULL
);


--
-- Name: users_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.users_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: users_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.users_id_seq OWNED BY public.users.id;


--
-- Name: waypoint_plans; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.waypoint_plans (
    id bigint NOT NULL,
    name character varying(255) NOT NULL,
    created_by_username character varying(255) NOT NULL,
    last_modified_by_username character varying(255),
    creation_date_time timestamp without time zone NOT NULL,
    modification_date_time timestamp without time zone,
    group_id bigint NOT NULL,
    locked boolean NOT NULL,
    locked_by_username character varying(255),
    date_time_of_lock timestamp without time zone,
    waypoint_traversal_option integer NOT NULL,
    initial_waypoint_specification character varying(255) NOT NULL
);


--
-- Name: waypoint_plans_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.waypoint_plans_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: waypoint_plans_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.waypoint_plans_id_seq OWNED BY public.waypoint_plans.id;


--
-- Name: wms_layer_setting_formats; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.wms_layer_setting_formats (
    id bigint NOT NULL,
    name character varying(255) NOT NULL
);


--
-- Name: wms_layer_setting_formats_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.wms_layer_setting_formats_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: wms_layer_setting_formats_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.wms_layer_setting_formats_id_seq OWNED BY public.wms_layer_setting_formats.id;


--
-- Name: yo_plans; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.yo_plans (
    id bigint NOT NULL,
    name character varying(255) NOT NULL,
    created_by_username character varying(255) NOT NULL,
    last_modified_by_username character varying(255),
    creation_date_time timestamp without time zone NOT NULL,
    modification_date_time timestamp without time zone,
    group_id bigint NOT NULL,
    locked boolean NOT NULL,
    locked_by_username character varying(255),
    date_time_of_lock timestamp without time zone,
    unlimited_cycles boolean NOT NULL,
    num_specified_cycles integer,
    dive_target_depth double precision NOT NULL,
    dive_target_altitude_enabled boolean NOT NULL,
    dive_target_altitude double precision,
    dive_angle_in_degrees double precision NOT NULL,
    climb_target_depth double precision NOT NULL,
    climb_angle_in_degrees double precision NOT NULL,
    autoballast_speed_control boolean NOT NULL,
    speed_control_total_ballast double precision,
    min_dive_depth_rate double precision,
    min_climb_depth_rate double precision,
    dive_buoy_pump_volume double precision,
    climb_buoy_pump_volume double precision
);


--
-- Name: yo_plans_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.yo_plans_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: yo_plans_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.yo_plans_id_seq OWNED BY public.yo_plans.id;


--
-- Name: zmodem_transfers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.zmodem_transfers (
    id bigint NOT NULL,
    transfer_type character varying(12) NOT NULL,
    transfer_status character varying(12) NOT NULL,
    dock_server_connection_id bigint NOT NULL,
    start_date_time timestamp without time zone NOT NULL,
    last_status_update_date_time timestamp without time zone NOT NULL,
    file_name character varying(255) NOT NULL,
    num_bytes_transferred bigint NOT NULL
);


--
-- Name: zmodem_transfers_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.zmodem_transfers_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: zmodem_transfers_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.zmodem_transfers_id_seq OWNED BY public.zmodem_transfers.id;


--
-- Name: abort_plans id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.abort_plans ALTER COLUMN id SET DEFAULT nextval('public.abort_plans_id_seq'::regclass);


--
-- Name: ad_details_user_customizations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ad_details_user_customizations ALTER COLUMN id SET DEFAULT nextval('public.ad_details_user_customizations_id_seq'::regclass);


--
-- Name: addv_options_states id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.addv_options_states ALTER COLUMN id SET DEFAULT nextval('public.addv_options_states_id_seq'::regclass);


--
-- Name: addv_pt_sensor_viz_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.addv_pt_sensor_viz_settings ALTER COLUMN id SET DEFAULT nextval('public.addv_pt_sensor_viz_settings_id_seq'::regclass);


--
-- Name: addv_sensor_selection_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.addv_sensor_selection_settings ALTER COLUMN id SET DEFAULT nextval('public.addv_sensor_selection_settings_id_seq'::regclass);


--
-- Name: admin_messages id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admin_messages ALTER COLUMN id SET DEFAULT nextval('public.admin_messages_id_seq'::regclass);


--
-- Name: api_keys id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.api_keys ALTER COLUMN id SET DEFAULT nextval('public.api_keys_id_seq'::regclass);


--
-- Name: autoexec_sensor_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.autoexec_sensor_settings ALTER COLUMN id SET DEFAULT nextval('public.autoexec_sensor_settings_id_seq'::regclass);


--
-- Name: core_service_offline_alerts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.core_service_offline_alerts ALTER COLUMN id SET DEFAULT nextval('public.core_service_offline_alerts_id_seq'::regclass);


--
-- Name: dashboard_group_selection_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dashboard_group_selection_settings ALTER COLUMN id SET DEFAULT nextval('public.dashboard_group_selection_settings_id_seq'::regclass);


--
-- Name: data_transmission_plan_rules id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.data_transmission_plan_rules ALTER COLUMN id SET DEFAULT nextval('public.data_transmission_plan_rules_id_seq'::regclass);


--
-- Name: data_transmission_plans id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.data_transmission_plans ALTER COLUMN id SET DEFAULT nextval('public.data_transmission_plans_id_seq'::regclass);


--
-- Name: default_map_tile_layer_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.default_map_tile_layer_settings ALTER COLUMN id SET DEFAULT nextval('public.default_map_tile_layer_settings_id_seq'::regclass);


--
-- Name: default_script_group_assignments id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.default_script_group_assignments ALTER COLUMN id SET DEFAULT nextval('public.default_script_group_assignments_id_seq'::regclass);


--
-- Name: default_wms_layer_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.default_wms_layer_settings ALTER COLUMN id SET DEFAULT nextval('public.default_wms_layer_settings_id_seq'::regclass);


--
-- Name: dep_miss_plan_fingerprints id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dep_miss_plan_fingerprints ALTER COLUMN id SET DEFAULT nextval('public.dep_miss_plan_fingerprints_id_seq'::regclass);


--
-- Name: deployment_log_notes id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.deployment_log_notes ALTER COLUMN id SET DEFAULT nextval('public.deployment_log_notes_id_seq'::regclass);


--
-- Name: deployment_specific_ordered_sensor_types id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.deployment_specific_ordered_sensor_types ALTER COLUMN id SET DEFAULT nextval('public.deployment_specific_ordered_sensor_types_id_seq'::regclass);


--
-- Name: deployment_surface_sensor_types id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.deployment_surface_sensor_types ALTER COLUMN id SET DEFAULT nextval('public.deployment_surface_sensor_types_id_seq'::regclass);


--
-- Name: depth_averaged_current_vectors id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.depth_averaged_current_vectors ALTER COLUMN id SET DEFAULT nextval('public.depth_averaged_current_vectors_id_seq'::regclass);


--
-- Name: disk_space_low_alerts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.disk_space_low_alerts ALTER COLUMN id SET DEFAULT nextval('public.disk_space_low_alerts_id_seq'::regclass);


--
-- Name: dock_server_connections id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dock_server_connections ALTER COLUMN id SET DEFAULT nextval('public.dock_server_connections_id_seq'::regclass);


--
-- Name: dock_server_ports id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dock_server_ports ALTER COLUMN id SET DEFAULT nextval('public.dock_server_ports_id_seq'::regclass);


--
-- Name: dss_fps_records id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dss_fps_records ALTER COLUMN id SET DEFAULT nextval('public.dss_fps_records_id_seq'::regclass);


--
-- Name: fli_dtpr_fingerprints id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.fli_dtpr_fingerprints ALTER COLUMN id SET DEFAULT nextval('public.fli_dtpr_fingerprints_id_seq'::regclass);


--
-- Name: geofence_points id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.geofence_points ALTER COLUMN id SET DEFAULT nextval('public.geofence_points_id_seq'::regclass);


--
-- Name: gl_scr_pause_to_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.gl_scr_pause_to_settings ALTER COLUMN id SET DEFAULT nextval('public.gl_scr_pause_to_settings_id_seq'::regclass);


--
-- Name: glider_dep_audit_events id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_dep_audit_events ALTER COLUMN id SET DEFAULT nextval('public.glider_dep_audit_events_id_seq'::regclass);


--
-- Name: glider_deployments id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_deployments ALTER COLUMN id SET DEFAULT nextval('public.glider_deployments_id_seq'::regclass);


--
-- Name: glider_dialogs id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_dialogs ALTER COLUMN id SET DEFAULT nextval('public.glider_dialogs_id_seq'::regclass);


--
-- Name: glider_enabled_proglets id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_enabled_proglets ALTER COLUMN id SET DEFAULT nextval('public.glider_enabled_proglets_id_seq'::regclass);


--
-- Name: glider_event_user_subscriptions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_event_user_subscriptions ALTER COLUMN id SET DEFAULT nextval('public.glider_event_user_subscriptions_id_seq'::regclass);


--
-- Name: glider_file_uploads id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_file_uploads ALTER COLUMN id SET DEFAULT nextval('public.glider_file_uploads_id_seq'::regclass);


--
-- Name: glider_installed_devices id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_installed_devices ALTER COLUMN id SET DEFAULT nextval('public.glider_installed_devices_id_seq'::regclass);


--
-- Name: glider_missed_connection_alerts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_missed_connection_alerts ALTER COLUMN id SET DEFAULT nextval('public.glider_missed_connection_alerts_id_seq'::regclass);


--
-- Name: glider_outside_geofence_alerts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_outside_geofence_alerts ALTER COLUMN id SET DEFAULT nextval('public.glider_outside_geofence_alerts_id_seq'::regclass);


--
-- Name: glider_science_data_plot_generation_records id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_science_data_plot_generation_records ALTER COLUMN id SET DEFAULT nextval('public.glider_science_data_plot_generation_records_id_seq'::regclass);


--
-- Name: glider_science_data_plot_generation_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_science_data_plot_generation_settings ALTER COLUMN id SET DEFAULT nextval('public.glider_science_data_plot_generation_settings_id_seq'::regclass);


--
-- Name: glider_script_assignments id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_script_assignments ALTER COLUMN id SET DEFAULT nextval('public.glider_script_assignments_id_seq'::regclass);


--
-- Name: glider_specific_surface_sensor_threshold_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_specific_surface_sensor_threshold_settings ALTER COLUMN id SET DEFAULT nextval('public.glider_specific_surface_sensor_threshold_settings_id_seq'::regclass);


--
-- Name: glider_started_initial_mission_alerts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_started_initial_mission_alerts ALTER COLUMN id SET DEFAULT nextval('public.glider_started_initial_mission_alerts_id_seq'::regclass);


--
-- Name: glider_started_last_gasp_mission_alerts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_started_last_gasp_mission_alerts ALTER COLUMN id SET DEFAULT nextval('public.glider_started_last_gasp_mission_alerts_id_seq'::regclass);


--
-- Name: glider_states id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_states ALTER COLUMN id SET DEFAULT nextval('public.glider_states_id_seq'::regclass);


--
-- Name: glider_terminal_command_history_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_terminal_command_history_settings ALTER COLUMN id SET DEFAULT nextval('public.glider_terminal_command_history_settings_id_seq'::regclass);


--
-- Name: gliders id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.gliders ALTER COLUMN id SET DEFAULT nextval('public.gliders_id_seq'::regclass);


--
-- Name: group_specific_surface_sensor_threshold_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_specific_surface_sensor_threshold_settings ALTER COLUMN id SET DEFAULT nextval('public.group_specific_surface_sensor_threshold_settings_id_seq'::regclass);


--
-- Name: groups id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.groups ALTER COLUMN id SET DEFAULT nextval('public.groups_id_seq'::regclass);


--
-- Name: hide_unselected_deployments_on_map_selection_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.hide_unselected_deployments_on_map_selection_settings ALTER COLUMN id SET DEFAULT nextval('public.hide_unselected_deployments_on_map_selection_settings_id_seq'::regclass);


--
-- Name: kmz_access_tokens id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.kmz_access_tokens ALTER COLUMN id SET DEFAULT nextval('public.kmz_access_tokens_id_seq'::regclass);


--
-- Name: last_x_days_ad_me_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.last_x_days_ad_me_settings ALTER COLUMN id SET DEFAULT nextval('public.last_x_days_ad_me_settings_id_seq'::regclass);


--
-- Name: last_x_days_dashboard_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.last_x_days_dashboard_settings ALTER COLUMN id SET DEFAULT nextval('public.last_x_days_dashboard_settings_id_seq'::regclass);


--
-- Name: lts_sensor_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.lts_sensor_settings ALTER COLUMN id SET DEFAULT nextval('public.lts_sensor_settings_id_seq'::regclass);


--
-- Name: masterdata_import_records id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.masterdata_import_records ALTER COLUMN id SET DEFAULT nextval('public.masterdata_import_records_id_seq'::regclass);


--
-- Name: max_hours_between_callins_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.max_hours_between_callins_settings ALTER COLUMN id SET DEFAULT nextval('public.max_hours_between_callins_settings_id_seq'::regclass);


--
-- Name: missing_cache_file_alerts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.missing_cache_file_alerts ALTER COLUMN id SET DEFAULT nextval('public.missing_cache_file_alerts_id_seq'::regclass);


--
-- Name: mission_execution_abort_alerts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_execution_abort_alerts ALTER COLUMN id SET DEFAULT nextval('public.mission_execution_abort_alerts_id_seq'::regclass);


--
-- Name: mission_execution_segments id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_execution_segments ALTER COLUMN id SET DEFAULT nextval('public.mission_execution_segments_id_seq'::regclass);


--
-- Name: mission_executions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_executions ALTER COLUMN id SET DEFAULT nextval('public.mission_executions_id_seq'::regclass);


--
-- Name: mission_plan_assignments id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_plan_assignments ALTER COLUMN id SET DEFAULT nextval('public.mission_plan_assignments_id_seq'::regclass);


--
-- Name: mission_plans id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_plans ALTER COLUMN id SET DEFAULT nextval('public.mission_plans_id_seq'::regclass);


--
-- Name: mission_sensor_plans id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_sensor_plans ALTER COLUMN id SET DEFAULT nextval('public.mission_sensor_plans_id_seq'::regclass);


--
-- Name: modem_command_file_submissions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.modem_command_file_submissions ALTER COLUMN id SET DEFAULT nextval('public.modem_command_file_submissions_id_seq'::regclass);


--
-- Name: modem_directive_audit_records id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.modem_directive_audit_records ALTER COLUMN id SET DEFAULT nextval('public.modem_directive_audit_records_id_seq'::regclass);


--
-- Name: modem_glider_data_sections id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.modem_glider_data_sections ALTER COLUMN id SET DEFAULT nextval('public.modem_glider_data_sections_id_seq'::regclass);


--
-- Name: modem_moorings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.modem_moorings ALTER COLUMN id SET DEFAULT nextval('public.modem_moorings_id_seq'::regclass);


--
-- Name: modem_request_submissions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.modem_request_submissions ALTER COLUMN id SET DEFAULT nextval('public.modem_request_submissions_id_seq'::regclass);


--
-- Name: no_comms_sprs id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.no_comms_sprs ALTER COLUMN id SET DEFAULT nextval('public.no_comms_sprs_id_seq'::regclass);


--
-- Name: non_ud_plot_types id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.non_ud_plot_types ALTER COLUMN id SET DEFAULT nextval('public.non_ud_plot_types_id_seq'::regclass);


--
-- Name: non_ud_pt_dvds id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.non_ud_pt_dvds ALTER COLUMN id SET DEFAULT nextval('public.non_ud_pt_dvds_id_seq'::regclass);


--
-- Name: non_ud_pt_y_axes id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.non_ud_pt_y_axes ALTER COLUMN id SET DEFAULT nextval('public.non_ud_pt_y_axes_id_seq'::regclass);


--
-- Name: out_of_band_abort_alerts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.out_of_band_abort_alerts ALTER COLUMN id SET DEFAULT nextval('public.out_of_band_abort_alerts_id_seq'::regclass);


--
-- Name: planned_waypoint_fingerprints id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.planned_waypoint_fingerprints ALTER COLUMN id SET DEFAULT nextval('public.planned_waypoint_fingerprints_id_seq'::regclass);


--
-- Name: planned_waypoints id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.planned_waypoints ALTER COLUMN id SET DEFAULT nextval('public.planned_waypoints_id_seq'::regclass);


--
-- Name: port_command_submissions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.port_command_submissions ALTER COLUMN id SET DEFAULT nextval('public.port_command_submissions_id_seq'::regclass);


--
-- Name: pri_surface_plan_rule_fingerprints id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pri_surface_plan_rule_fingerprints ALTER COLUMN id SET DEFAULT nextval('public.pri_surface_plan_rule_fingerprints_id_seq'::regclass);


--
-- Name: prioritizable_sprs id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prioritizable_sprs ALTER COLUMN id SET DEFAULT nextval('public.prioritizable_sprs_id_seq'::regclass);


--
-- Name: processed_sensor_data_files id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.processed_sensor_data_files ALTER COLUMN id SET DEFAULT nextval('public.processed_sensor_data_files_id_seq'::regclass);


--
-- Name: progress_of_assigned_waypoint_plans id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.progress_of_assigned_waypoint_plans ALTER COLUMN id SET DEFAULT nextval('public.progress_of_assigned_waypoint_plans_id_seq'::regclass);


--
-- Name: project_selection_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.project_selection_settings ALTER COLUMN id SET DEFAULT nextval('public.project_selection_settings_id_seq'::regclass);


--
-- Name: projects id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.projects ALTER COLUMN id SET DEFAULT nextval('public.projects_id_seq'::regclass);


--
-- Name: restricted_glider_access_records id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.restricted_glider_access_records ALTER COLUMN id SET DEFAULT nextval('public.restricted_glider_access_records_id_seq'::regclass);


--
-- Name: roles role_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roles ALTER COLUMN role_id SET DEFAULT nextval('public.roles_role_id_seq'::regclass);


--
-- Name: sampling_plan_rule_fingerprints id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sampling_plan_rule_fingerprints ALTER COLUMN id SET DEFAULT nextval('public.sampling_plan_rule_fingerprints_id_seq'::regclass);


--
-- Name: sampling_plan_rules id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sampling_plan_rules ALTER COLUMN id SET DEFAULT nextval('public.sampling_plan_rules_id_seq'::regclass);


--
-- Name: sampling_plans id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sampling_plans ALTER COLUMN id SET DEFAULT nextval('public.sampling_plans_id_seq'::regclass);


--
-- Name: sampling_sensor_types id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sampling_sensor_types ALTER COLUMN id SET DEFAULT nextval('public.sampling_sensor_types_id_seq'::regclass);


--
-- Name: sci_dtpr_fingerprints id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sci_dtpr_fingerprints ALTER COLUMN id SET DEFAULT nextval('public.sci_dtpr_fingerprints_id_seq'::regclass);


--
-- Name: script_file_uploads id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.script_file_uploads ALTER COLUMN id SET DEFAULT nextval('public.script_file_uploads_id_seq'::regclass);


--
-- Name: sensor_data_file_samples id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sensor_data_file_samples ALTER COLUMN id SET DEFAULT nextval('public.sensor_data_file_samples_id_seq'::regclass);


--
-- Name: sensor_data_files id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sensor_data_files ALTER COLUMN id SET DEFAULT nextval('public.sensor_data_files_id_seq'::regclass);


--
-- Name: sensor_sample_out_of_range_alerts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sensor_sample_out_of_range_alerts ALTER COLUMN id SET DEFAULT nextval('public.sensor_sample_out_of_range_alerts_id_seq'::regclass);


--
-- Name: sensor_types id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sensor_types ALTER COLUMN id SET DEFAULT nextval('public.sensor_types_id_seq'::regclass);


--
-- Name: shared_user_kmls id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.shared_user_kmls ALTER COLUMN id SET DEFAULT nextval('public.shared_user_kmls_id_seq'::regclass);


--
-- Name: shared_user_markers id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.shared_user_markers ALTER COLUMN id SET DEFAULT nextval('public.shared_user_markers_id_seq'::regclass);


--
-- Name: show_depth_averaged_current_vectors_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.show_depth_averaged_current_vectors_settings ALTER COLUMN id SET DEFAULT nextval('public.show_depth_averaged_current_vectors_settings_id_seq'::regclass);


--
-- Name: show_latest_glider_position_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.show_latest_glider_position_settings ALTER COLUMN id SET DEFAULT nextval('public.show_latest_glider_position_settings_id_seq'::regclass);


--
-- Name: show_main_menu_bar_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.show_main_menu_bar_settings ALTER COLUMN id SET DEFAULT nextval('public.show_main_menu_bar_settings_id_seq'::regclass);


--
-- Name: show_surface_movements_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.show_surface_movements_settings ALTER COLUMN id SET DEFAULT nextval('public.show_surface_movements_settings_id_seq'::regclass);


--
-- Name: stock_mission_plan_install_status id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_mission_plan_install_status ALTER COLUMN id SET DEFAULT nextval('public.stock_mission_plan_install_status_id_seq'::regclass);


--
-- Name: surface_event_errors_alerts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.surface_event_errors_alerts ALTER COLUMN id SET DEFAULT nextval('public.surface_event_errors_alerts_id_seq'::regclass);


--
-- Name: surface_events id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.surface_events ALTER COLUMN id SET DEFAULT nextval('public.surface_events_id_seq'::regclass);


--
-- Name: surface_movements id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.surface_movements ALTER COLUMN id SET DEFAULT nextval('public.surface_movements_id_seq'::regclass);


--
-- Name: surface_plans id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.surface_plans ALTER COLUMN id SET DEFAULT nextval('public.surface_plans_id_seq'::regclass);


--
-- Name: surface_sensor_samples id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.surface_sensor_samples ALTER COLUMN id SET DEFAULT nextval('public.surface_sensor_samples_id_seq'::regclass);


--
-- Name: transmitted_glider_file_archives id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.transmitted_glider_file_archives ALTER COLUMN id SET DEFAULT nextval('public.transmitted_glider_file_archives_id_seq'::regclass);


--
-- Name: ud_plot_types id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ud_plot_types ALTER COLUMN id SET DEFAULT nextval('public.ud_plot_types_id_seq'::regclass);


--
-- Name: ud_pt_dvds id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ud_pt_dvds ALTER COLUMN id SET DEFAULT nextval('public.ud_pt_dvds_id_seq'::regclass);


--
-- Name: ud_pt_y_axes id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ud_pt_y_axes ALTER COLUMN id SET DEFAULT nextval('public.ud_pt_y_axes_id_seq'::regclass);


--
-- Name: unprocessed_sensor_data_files id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.unprocessed_sensor_data_files ALTER COLUMN id SET DEFAULT nextval('public.unprocessed_sensor_data_files_id_seq'::regclass);


--
-- Name: unseen_deployment_log_notes id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.unseen_deployment_log_notes ALTER COLUMN id SET DEFAULT nextval('public.unseen_deployment_log_notes_id_seq'::regclass);


--
-- Name: used_mission_files id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.used_mission_files ALTER COLUMN id SET DEFAULT nextval('public.used_mission_files_id_seq'::regclass);


--
-- Name: user_glider_sp_audio_ev_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_glider_sp_audio_ev_settings ALTER COLUMN id SET DEFAULT nextval('public.user_glider_sp_audio_ev_settings_id_seq'::regclass);


--
-- Name: user_glider_terminal_time_records id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_glider_terminal_time_records ALTER COLUMN id SET DEFAULT nextval('public.user_glider_terminal_time_records_id_seq'::regclass);


--
-- Name: user_group_role_associations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_group_role_associations ALTER COLUMN id SET DEFAULT nextval('public.user_group_role_associations_id_seq'::regclass);


--
-- Name: user_group_sp_audio_ev_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_group_sp_audio_ev_settings ALTER COLUMN id SET DEFAULT nextval('public.user_group_sp_audio_ev_settings_id_seq'::regclass);


--
-- Name: user_kmls id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_kmls ALTER COLUMN id SET DEFAULT nextval('public.user_kmls_id_seq'::regclass);


--
-- Name: user_layer_style_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_layer_style_settings ALTER COLUMN id SET DEFAULT nextval('public.user_layer_style_settings_id_seq'::regclass);


--
-- Name: user_map_tile_layer_setting_share_offerings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_map_tile_layer_setting_share_offerings ALTER COLUMN id SET DEFAULT nextval('public.user_map_tile_layer_setting_share_offerings_id_seq'::regclass);


--
-- Name: user_map_tile_layer_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_map_tile_layer_settings ALTER COLUMN id SET DEFAULT nextval('public.user_map_tile_layer_settings_id_seq'::regclass);


--
-- Name: user_markers id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_markers ALTER COLUMN id SET DEFAULT nextval('public.user_markers_id_seq'::regclass);


--
-- Name: user_sensor_plot_type_share_offerings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_sensor_plot_type_share_offerings ALTER COLUMN id SET DEFAULT nextval('public.user_sensor_plot_type_share_offerings_id_seq'::regclass);


--
-- Name: user_wms_layer_setting_share_offerings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_wms_layer_setting_share_offerings ALTER COLUMN id SET DEFAULT nextval('public.user_wms_layer_setting_share_offerings_id_seq'::regclass);


--
-- Name: user_wms_layer_settings id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_wms_layer_settings ALTER COLUMN id SET DEFAULT nextval('public.user_wms_layer_settings_id_seq'::regclass);


--
-- Name: users id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users ALTER COLUMN id SET DEFAULT nextval('public.users_id_seq'::regclass);


--
-- Name: waypoint_plans id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.waypoint_plans ALTER COLUMN id SET DEFAULT nextval('public.waypoint_plans_id_seq'::regclass);


--
-- Name: wms_layer_setting_formats id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.wms_layer_setting_formats ALTER COLUMN id SET DEFAULT nextval('public.wms_layer_setting_formats_id_seq'::regclass);


--
-- Name: yo_plans id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.yo_plans ALTER COLUMN id SET DEFAULT nextval('public.yo_plans_id_seq'::regclass);


--
-- Name: zmodem_transfers id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.zmodem_transfers ALTER COLUMN id SET DEFAULT nextval('public.zmodem_transfers_id_seq'::regclass);


--
-- Name: abort_plans abort_plans_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.abort_plans
    ADD CONSTRAINT abort_plans_pkey PRIMARY KEY (id);


--
-- Name: ad_details_user_customizations ad_details_user_customizations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ad_details_user_customizations
    ADD CONSTRAINT ad_details_user_customizations_pkey PRIMARY KEY (id);


--
-- Name: addv_options_states addv_options_states_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.addv_options_states
    ADD CONSTRAINT addv_options_states_pkey PRIMARY KEY (id);


--
-- Name: addv_pt_sensor_viz_settings addv_pt_sensor_viz_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.addv_pt_sensor_viz_settings
    ADD CONSTRAINT addv_pt_sensor_viz_settings_pkey PRIMARY KEY (id);


--
-- Name: addv_sensor_selection_settings addv_sensor_selection_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.addv_sensor_selection_settings
    ADD CONSTRAINT addv_sensor_selection_settings_pkey PRIMARY KEY (id);


--
-- Name: admin_messages admin_messages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admin_messages
    ADD CONSTRAINT admin_messages_pkey PRIMARY KEY (id);


--
-- Name: api_keys api_keys_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.api_keys
    ADD CONSTRAINT api_keys_pkey PRIMARY KEY (id);


--
-- Name: autoexec_sensor_settings autoexec_sensor_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.autoexec_sensor_settings
    ADD CONSTRAINT autoexec_sensor_settings_pkey PRIMARY KEY (id);


--
-- Name: core_service_offline_alerts core_service_offline_alerts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.core_service_offline_alerts
    ADD CONSTRAINT core_service_offline_alerts_pkey PRIMARY KEY (id);


--
-- Name: dashboard_group_selection_settings dashboard_group_selection_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dashboard_group_selection_settings
    ADD CONSTRAINT dashboard_group_selection_settings_pkey PRIMARY KEY (id);


--
-- Name: data_transmission_plan_rules data_transmission_plan_rules_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.data_transmission_plan_rules
    ADD CONSTRAINT data_transmission_plan_rules_pkey PRIMARY KEY (id);


--
-- Name: data_transmission_plans data_transmission_plans_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.data_transmission_plans
    ADD CONSTRAINT data_transmission_plans_pkey PRIMARY KEY (id);


--
-- Name: default_map_tile_layer_settings default_map_tile_layer_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.default_map_tile_layer_settings
    ADD CONSTRAINT default_map_tile_layer_settings_pkey PRIMARY KEY (id);


--
-- Name: default_script_group_assignments default_script_group_assignments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.default_script_group_assignments
    ADD CONSTRAINT default_script_group_assignments_pkey PRIMARY KEY (id);


--
-- Name: default_wms_layer_settings default_wms_layer_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.default_wms_layer_settings
    ADD CONSTRAINT default_wms_layer_settings_pkey PRIMARY KEY (id);


--
-- Name: dep_miss_plan_fingerprints dep_miss_plan_fingerprints_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dep_miss_plan_fingerprints
    ADD CONSTRAINT dep_miss_plan_fingerprints_pkey PRIMARY KEY (id);


--
-- Name: deployment_log_notes deployment_log_notes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.deployment_log_notes
    ADD CONSTRAINT deployment_log_notes_pkey PRIMARY KEY (id);


--
-- Name: deployment_surface_sensor_types deployment_surface_sensor_types_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.deployment_surface_sensor_types
    ADD CONSTRAINT deployment_surface_sensor_types_pkey PRIMARY KEY (id);


--
-- Name: depth_averaged_current_vectors depth_averaged_current_vectors_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.depth_averaged_current_vectors
    ADD CONSTRAINT depth_averaged_current_vectors_pkey PRIMARY KEY (id);


--
-- Name: disk_space_low_alerts disk_space_low_alerts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.disk_space_low_alerts
    ADD CONSTRAINT disk_space_low_alerts_pkey PRIMARY KEY (id);


--
-- Name: dock_server_connections dock_server_connections_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dock_server_connections
    ADD CONSTRAINT dock_server_connections_pkey PRIMARY KEY (id);


--
-- Name: dock_server_ports dock_server_ports_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dock_server_ports
    ADD CONSTRAINT dock_server_ports_pkey PRIMARY KEY (id);


--
-- Name: dss_fps_records dss_fps_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dss_fps_records
    ADD CONSTRAINT dss_fps_records_pkey PRIMARY KEY (id);


--
-- Name: fli_dtpr_fingerprints fli_dtpr_fingerprints_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.fli_dtpr_fingerprints
    ADD CONSTRAINT fli_dtpr_fingerprints_pkey PRIMARY KEY (id);


--
-- Name: geofence_points geofence_points_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.geofence_points
    ADD CONSTRAINT geofence_points_pkey PRIMARY KEY (id);


--
-- Name: gl_scr_pause_to_settings gl_scr_pause_to_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.gl_scr_pause_to_settings
    ADD CONSTRAINT gl_scr_pause_to_settings_pkey PRIMARY KEY (id);


--
-- Name: glider_dep_audit_events glider_dep_audit_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_dep_audit_events
    ADD CONSTRAINT glider_dep_audit_events_pkey PRIMARY KEY (id);


--
-- Name: glider_deployments glider_deployments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_deployments
    ADD CONSTRAINT glider_deployments_pkey PRIMARY KEY (id);


--
-- Name: glider_dialogs glider_dialogs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_dialogs
    ADD CONSTRAINT glider_dialogs_pkey PRIMARY KEY (id);


--
-- Name: glider_enabled_proglets glider_enabled_proglets_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_enabled_proglets
    ADD CONSTRAINT glider_enabled_proglets_pkey PRIMARY KEY (id);


--
-- Name: glider_event_user_subscriptions glider_event_user_subscriptions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_event_user_subscriptions
    ADD CONSTRAINT glider_event_user_subscriptions_pkey PRIMARY KEY (id);


--
-- Name: glider_file_uploads glider_file_uploads_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_file_uploads
    ADD CONSTRAINT glider_file_uploads_pkey PRIMARY KEY (id);


--
-- Name: glider_installed_devices glider_installed_devices_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_installed_devices
    ADD CONSTRAINT glider_installed_devices_pkey PRIMARY KEY (id);


--
-- Name: glider_missed_connection_alerts glider_missed_connection_alerts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_missed_connection_alerts
    ADD CONSTRAINT glider_missed_connection_alerts_pkey PRIMARY KEY (id);


--
-- Name: glider_outside_geofence_alerts glider_outside_geofence_alerts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_outside_geofence_alerts
    ADD CONSTRAINT glider_outside_geofence_alerts_pkey PRIMARY KEY (id);


--
-- Name: glider_science_data_plot_generation_records glider_science_data_plot_generation_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_science_data_plot_generation_records
    ADD CONSTRAINT glider_science_data_plot_generation_records_pkey PRIMARY KEY (id);


--
-- Name: glider_science_data_plot_generation_settings glider_science_data_plot_generation_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_science_data_plot_generation_settings
    ADD CONSTRAINT glider_science_data_plot_generation_settings_pkey PRIMARY KEY (id);


--
-- Name: glider_script_assignments glider_script_assignments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_script_assignments
    ADD CONSTRAINT glider_script_assignments_pkey PRIMARY KEY (id);


--
-- Name: glider_specific_surface_sensor_threshold_settings glider_specific_surface_sensor_threshold_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_specific_surface_sensor_threshold_settings
    ADD CONSTRAINT glider_specific_surface_sensor_threshold_settings_pkey PRIMARY KEY (id);


--
-- Name: glider_started_initial_mission_alerts glider_started_initial_mission_alerts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_started_initial_mission_alerts
    ADD CONSTRAINT glider_started_initial_mission_alerts_pkey PRIMARY KEY (id);


--
-- Name: glider_started_last_gasp_mission_alerts glider_started_last_gasp_mission_alerts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_started_last_gasp_mission_alerts
    ADD CONSTRAINT glider_started_last_gasp_mission_alerts_pkey PRIMARY KEY (id);


--
-- Name: glider_states glider_states_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_states
    ADD CONSTRAINT glider_states_pkey PRIMARY KEY (id);


--
-- Name: glider_terminal_command_history_settings glider_terminal_command_history_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_terminal_command_history_settings
    ADD CONSTRAINT glider_terminal_command_history_settings_pkey PRIMARY KEY (id);


--
-- Name: gliders gliders_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.gliders
    ADD CONSTRAINT gliders_pkey PRIMARY KEY (id);


--
-- Name: group_specific_surface_sensor_threshold_settings group_specific_surface_sensor_threshold_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_specific_surface_sensor_threshold_settings
    ADD CONSTRAINT group_specific_surface_sensor_threshold_settings_pkey PRIMARY KEY (id);


--
-- Name: groups groups_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.groups
    ADD CONSTRAINT groups_pkey PRIMARY KEY (id);


--
-- Name: hide_unselected_deployments_on_map_selection_settings hide_unselected_deployments_on_map_selection_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.hide_unselected_deployments_on_map_selection_settings
    ADD CONSTRAINT hide_unselected_deployments_on_map_selection_settings_pkey PRIMARY KEY (id);


--
-- Name: kmz_access_tokens kmz_access_tokens_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.kmz_access_tokens
    ADD CONSTRAINT kmz_access_tokens_pkey PRIMARY KEY (id);


--
-- Name: last_x_days_ad_me_settings last_x_days_ad_me_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.last_x_days_ad_me_settings
    ADD CONSTRAINT last_x_days_ad_me_settings_pkey PRIMARY KEY (id);


--
-- Name: last_x_days_dashboard_settings last_x_days_dashboard_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.last_x_days_dashboard_settings
    ADD CONSTRAINT last_x_days_dashboard_settings_pkey PRIMARY KEY (id);


--
-- Name: lts_sensor_settings lts_sensor_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.lts_sensor_settings
    ADD CONSTRAINT lts_sensor_settings_pkey PRIMARY KEY (id);


--
-- Name: masterdata_import_records masterdata_import_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.masterdata_import_records
    ADD CONSTRAINT masterdata_import_records_pkey PRIMARY KEY (id);


--
-- Name: max_hours_between_callins_settings max_hours_between_callins_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.max_hours_between_callins_settings
    ADD CONSTRAINT max_hours_between_callins_settings_pkey PRIMARY KEY (id);


--
-- Name: missing_cache_file_alerts missing_cache_file_alerts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.missing_cache_file_alerts
    ADD CONSTRAINT missing_cache_file_alerts_pkey PRIMARY KEY (id);


--
-- Name: mission_execution_abort_alerts mission_execution_abort_alerts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_execution_abort_alerts
    ADD CONSTRAINT mission_execution_abort_alerts_pkey PRIMARY KEY (id);


--
-- Name: mission_execution_segments mission_execution_segments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_execution_segments
    ADD CONSTRAINT mission_execution_segments_pkey PRIMARY KEY (id);


--
-- Name: mission_executions mission_executions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_executions
    ADD CONSTRAINT mission_executions_pkey PRIMARY KEY (id);


--
-- Name: mission_plan_assignments mission_plan_assignments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_plan_assignments
    ADD CONSTRAINT mission_plan_assignments_pkey PRIMARY KEY (id);


--
-- Name: mission_plans mission_plans_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_plans
    ADD CONSTRAINT mission_plans_pkey PRIMARY KEY (id);


--
-- Name: mission_sensor_plans mission_sensor_plans_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_sensor_plans
    ADD CONSTRAINT mission_sensor_plans_pkey PRIMARY KEY (id);


--
-- Name: modem_command_file_submissions modem_command_file_submissions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.modem_command_file_submissions
    ADD CONSTRAINT modem_command_file_submissions_pkey PRIMARY KEY (id);


--
-- Name: modem_directive_audit_records modem_directive_audit_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.modem_directive_audit_records
    ADD CONSTRAINT modem_directive_audit_records_pkey PRIMARY KEY (id);


--
-- Name: modem_glider_data_sections modem_glider_data_sections_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.modem_glider_data_sections
    ADD CONSTRAINT modem_glider_data_sections_pkey PRIMARY KEY (id);


--
-- Name: modem_moorings modem_moorings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.modem_moorings
    ADD CONSTRAINT modem_moorings_pkey PRIMARY KEY (id);


--
-- Name: modem_request_submissions modem_request_submissions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.modem_request_submissions
    ADD CONSTRAINT modem_request_submissions_pkey PRIMARY KEY (id);


--
-- Name: no_comms_sprs no_comms_sprs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.no_comms_sprs
    ADD CONSTRAINT no_comms_sprs_pkey PRIMARY KEY (id);


--
-- Name: non_ud_plot_types non_ud_plot_types_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.non_ud_plot_types
    ADD CONSTRAINT non_ud_plot_types_pkey PRIMARY KEY (id);


--
-- Name: non_ud_pt_dvds non_ud_pt_dvds_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.non_ud_pt_dvds
    ADD CONSTRAINT non_ud_pt_dvds_pkey PRIMARY KEY (id);


--
-- Name: non_ud_pt_y_axes non_ud_pt_y_axes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.non_ud_pt_y_axes
    ADD CONSTRAINT non_ud_pt_y_axes_pkey PRIMARY KEY (id);


--
-- Name: out_of_band_abort_alerts out_of_band_abort_alerts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.out_of_band_abort_alerts
    ADD CONSTRAINT out_of_band_abort_alerts_pkey PRIMARY KEY (id);


--
-- Name: planned_waypoint_fingerprints planned_waypoint_fingerprints_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.planned_waypoint_fingerprints
    ADD CONSTRAINT planned_waypoint_fingerprints_pkey PRIMARY KEY (id);


--
-- Name: planned_waypoints planned_waypoints_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.planned_waypoints
    ADD CONSTRAINT planned_waypoints_pkey PRIMARY KEY (id);


--
-- Name: port_command_submissions port_command_submissions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.port_command_submissions
    ADD CONSTRAINT port_command_submissions_pkey PRIMARY KEY (id);


--
-- Name: pri_surface_plan_rule_fingerprints pri_surface_plan_rule_fingerprints_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pri_surface_plan_rule_fingerprints
    ADD CONSTRAINT pri_surface_plan_rule_fingerprints_pkey PRIMARY KEY (id);


--
-- Name: prioritizable_sprs prioritizable_sprs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prioritizable_sprs
    ADD CONSTRAINT prioritizable_sprs_pkey PRIMARY KEY (id);


--
-- Name: processed_sensor_data_files processed_sensor_data_files_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.processed_sensor_data_files
    ADD CONSTRAINT processed_sensor_data_files_pkey PRIMARY KEY (id);


--
-- Name: progress_of_assigned_waypoint_plans progress_of_assigned_waypoint_plans_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.progress_of_assigned_waypoint_plans
    ADD CONSTRAINT progress_of_assigned_waypoint_plans_pkey PRIMARY KEY (id);


--
-- Name: project_selection_settings project_selection_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.project_selection_settings
    ADD CONSTRAINT project_selection_settings_pkey PRIMARY KEY (id);


--
-- Name: projects projects_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.projects
    ADD CONSTRAINT projects_pkey PRIMARY KEY (id);


--
-- Name: restricted_glider_access_records restricted_glider_access_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.restricted_glider_access_records
    ADD CONSTRAINT restricted_glider_access_records_pkey PRIMARY KEY (id);


--
-- Name: roles roles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roles
    ADD CONSTRAINT roles_pkey PRIMARY KEY (role_id);


--
-- Name: sampling_plan_rule_fingerprints sampling_plan_rule_fingerprints_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sampling_plan_rule_fingerprints
    ADD CONSTRAINT sampling_plan_rule_fingerprints_pkey PRIMARY KEY (id);


--
-- Name: sampling_plan_rules sampling_plan_rules_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sampling_plan_rules
    ADD CONSTRAINT sampling_plan_rules_pkey PRIMARY KEY (id);


--
-- Name: sampling_plans sampling_plans_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sampling_plans
    ADD CONSTRAINT sampling_plans_pkey PRIMARY KEY (id);


--
-- Name: sampling_sensor_types sampling_sensor_types_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sampling_sensor_types
    ADD CONSTRAINT sampling_sensor_types_pkey PRIMARY KEY (id);


--
-- Name: sci_dtpr_fingerprints sci_dtpr_fingerprints_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sci_dtpr_fingerprints
    ADD CONSTRAINT sci_dtpr_fingerprints_pkey PRIMARY KEY (id);


--
-- Name: script_file_uploads script_file_uploads_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.script_file_uploads
    ADD CONSTRAINT script_file_uploads_pkey PRIMARY KEY (id);


--
-- Name: sensor_data_file_samples sensor_data_file_samples_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sensor_data_file_samples
    ADD CONSTRAINT sensor_data_file_samples_pkey PRIMARY KEY (id);


--
-- Name: sensor_data_files sensor_data_files_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sensor_data_files
    ADD CONSTRAINT sensor_data_files_pkey PRIMARY KEY (id);


--
-- Name: sensor_sample_out_of_range_alerts sensor_sample_out_of_range_alerts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sensor_sample_out_of_range_alerts
    ADD CONSTRAINT sensor_sample_out_of_range_alerts_pkey PRIMARY KEY (id);


--
-- Name: sensor_types sensor_types_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sensor_types
    ADD CONSTRAINT sensor_types_pkey PRIMARY KEY (id);


--
-- Name: shared_user_kmls shared_user_kmls_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.shared_user_kmls
    ADD CONSTRAINT shared_user_kmls_pkey PRIMARY KEY (id);


--
-- Name: shared_user_markers shared_user_markers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.shared_user_markers
    ADD CONSTRAINT shared_user_markers_pkey PRIMARY KEY (id);


--
-- Name: show_depth_averaged_current_vectors_settings show_depth_averaged_current_vectors_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.show_depth_averaged_current_vectors_settings
    ADD CONSTRAINT show_depth_averaged_current_vectors_settings_pkey PRIMARY KEY (id);


--
-- Name: show_latest_glider_position_settings show_latest_glider_position_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.show_latest_glider_position_settings
    ADD CONSTRAINT show_latest_glider_position_settings_pkey PRIMARY KEY (id);


--
-- Name: show_main_menu_bar_settings show_main_menu_bar_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.show_main_menu_bar_settings
    ADD CONSTRAINT show_main_menu_bar_settings_pkey PRIMARY KEY (id);


--
-- Name: show_surface_movements_settings show_surface_movements_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.show_surface_movements_settings
    ADD CONSTRAINT show_surface_movements_settings_pkey PRIMARY KEY (id);


--
-- Name: stock_mission_plan_install_status stock_mission_plan_install_status_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_mission_plan_install_status
    ADD CONSTRAINT stock_mission_plan_install_status_pkey PRIMARY KEY (id);


--
-- Name: surface_event_errors_alerts surface_event_errors_alerts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.surface_event_errors_alerts
    ADD CONSTRAINT surface_event_errors_alerts_pkey PRIMARY KEY (id);


--
-- Name: surface_events surface_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.surface_events
    ADD CONSTRAINT surface_events_pkey PRIMARY KEY (id);


--
-- Name: surface_movements surface_movements_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.surface_movements
    ADD CONSTRAINT surface_movements_pkey PRIMARY KEY (id);


--
-- Name: surface_plans surface_plans_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.surface_plans
    ADD CONSTRAINT surface_plans_pkey PRIMARY KEY (id);


--
-- Name: surface_sensor_samples surface_sensor_samples_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.surface_sensor_samples
    ADD CONSTRAINT surface_sensor_samples_pkey PRIMARY KEY (id);


--
-- Name: transmitted_glider_file_archives transmitted_glider_file_archives_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.transmitted_glider_file_archives
    ADD CONSTRAINT transmitted_glider_file_archives_pkey PRIMARY KEY (id);


--
-- Name: ud_plot_types ud_plot_types_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ud_plot_types
    ADD CONSTRAINT ud_plot_types_pkey PRIMARY KEY (id);


--
-- Name: ud_pt_dvds ud_pt_dvds_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ud_pt_dvds
    ADD CONSTRAINT ud_pt_dvds_pkey PRIMARY KEY (id);


--
-- Name: ud_pt_y_axes ud_pt_y_axes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ud_pt_y_axes
    ADD CONSTRAINT ud_pt_y_axes_pkey PRIMARY KEY (id);


--
-- Name: projects uk_1e447b96pedrvtxw44ot4qxem; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.projects
    ADD CONSTRAINT uk_1e447b96pedrvtxw44ot4qxem UNIQUE (name);


--
-- Name: sensor_types uk_3srin0v5qwucfl78n4q2amtyx; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sensor_types
    ADD CONSTRAINT uk_3srin0v5qwucfl78n4q2amtyx UNIQUE (name);


--
-- Name: user_map_tile_layer_settings uk_6730vl2f564b5ih2lonft3mpm; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_map_tile_layer_settings
    ADD CONSTRAINT uk_6730vl2f564b5ih2lonft3mpm UNIQUE (user_id, name);


--
-- Name: users uk_6dotkott2kjsp8vw4d0m25fb7; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT uk_6dotkott2kjsp8vw4d0m25fb7 UNIQUE (email);


--
-- Name: glider_deployments uk_6li5cvg91wh9oqfl16nc861fq; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_deployments
    ADD CONSTRAINT uk_6li5cvg91wh9oqfl16nc861fq UNIQUE (tag);


--
-- Name: roles uk_716hgxp60ym1lifrdgp67xt5k; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roles
    ADD CONSTRAINT uk_716hgxp60ym1lifrdgp67xt5k UNIQUE (role_name);


--
-- Name: groups uk_7o859iyhxd19rv4hywgdvu2v4; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.groups
    ADD CONSTRAINT uk_7o859iyhxd19rv4hywgdvu2v4 UNIQUE (group_name);


--
-- Name: abort_plans uk_abort_plans; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.abort_plans
    ADD CONSTRAINT uk_abort_plans UNIQUE (name, group_id);


--
-- Name: ad_details_user_customizations uk_ad_details_user_customizations; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ad_details_user_customizations
    ADD CONSTRAINT uk_ad_details_user_customizations UNIQUE (user_id);


--
-- Name: addv_options_states uk_addv_options_states; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.addv_options_states
    ADD CONSTRAINT uk_addv_options_states UNIQUE (user_id, glider_deployment_id);


--
-- Name: addv_pt_sensor_viz_settings uk_addv_pt_sensor_viz_settings; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.addv_pt_sensor_viz_settings
    ADD CONSTRAINT uk_addv_pt_sensor_viz_settings UNIQUE (addv_options_state_id, sensor_type_id);


--
-- Name: addv_sensor_selection_settings uk_addv_sensor_selection_settings; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.addv_sensor_selection_settings
    ADD CONSTRAINT uk_addv_sensor_selection_settings UNIQUE (addv_options_state_id, sensor_type_id);


--
-- Name: api_keys uk_ak_client_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.api_keys
    ADD CONSTRAINT uk_ak_client_id UNIQUE (client_id);


--
-- Name: api_keys uk_ak_user; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.api_keys
    ADD CONSTRAINT uk_ak_user UNIQUE (user_id);


--
-- Name: autoexec_sensor_settings uk_autoexec_sensor_settings; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.autoexec_sensor_settings
    ADD CONSTRAINT uk_autoexec_sensor_settings UNIQUE (glider_id, sensor_type_id);


--
-- Name: glider_deployments uk_avi87t7i0wn29qa98gtivb711; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_deployments
    ADD CONSTRAINT uk_avi87t7i0wn29qa98gtivb711 UNIQUE (name);


--
-- Name: gliders uk_b9pmra0s5qalcm3lmh31gyt31; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.gliders
    ADD CONSTRAINT uk_b9pmra0s5qalcm3lmh31gyt31 UNIQUE (name);


--
-- Name: dashboard_group_selection_settings uk_dash_group_selection_settings; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dashboard_group_selection_settings
    ADD CONSTRAINT uk_dash_group_selection_settings UNIQUE (user_id, group_id);


--
-- Name: data_transmission_plan_rules uk_data_transmission_plan_rules; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.data_transmission_plan_rules
    ADD CONSTRAINT uk_data_transmission_plan_rules UNIQUE (data_transmission_plan_id, sensor_type_id);


--
-- Name: data_transmission_plans uk_data_transmission_plans; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.data_transmission_plans
    ADD CONSTRAINT uk_data_transmission_plans UNIQUE (name, group_id);


--
-- Name: default_script_group_assignments uk_default_script_group_assignments; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.default_script_group_assignments
    ADD CONSTRAINT uk_default_script_group_assignments UNIQUE (group_id);


--
-- Name: dep_miss_plan_fingerprints uk_dep_miss_plan_fingerprints; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dep_miss_plan_fingerprints
    ADD CONSTRAINT uk_dep_miss_plan_fingerprints UNIQUE (deployment_id);


--
-- Name: deployment_specific_ordered_sensor_types uk_deployment_specific_ordered_sensor_types; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.deployment_specific_ordered_sensor_types
    ADD CONSTRAINT uk_deployment_specific_ordered_sensor_types UNIQUE (user_id, deployment_id, sensor_type_id);


--
-- Name: deployment_surface_sensor_types uk_deployment_surface_sensor_types; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.deployment_surface_sensor_types
    ADD CONSTRAINT uk_deployment_surface_sensor_types UNIQUE (deployment_id, surface_sensor_type_id);


--
-- Name: depth_averaged_current_vectors uk_depth_averaged_current_vectors; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.depth_averaged_current_vectors
    ADD CONSTRAINT uk_depth_averaged_current_vectors UNIQUE (surface_event_id, water_vx_surface_sensor_sample_id, water_vy_surface_sensor_sample_id);


--
-- Name: dock_server_connections uk_dock_server_connections_log_file_path; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dock_server_connections
    ADD CONSTRAINT uk_dock_server_connections_log_file_path UNIQUE (log_file_path);


--
-- Name: dock_server_ports uk_dock_server_ports_port_name; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dock_server_ports
    ADD CONSTRAINT uk_dock_server_ports_port_name UNIQUE (port_name);


--
-- Name: wms_layer_setting_formats uk_dpdm6m3w9j40uskev69mkc1xj; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.wms_layer_setting_formats
    ADD CONSTRAINT uk_dpdm6m3w9j40uskev69mkc1xj UNIQUE (name);


--
-- Name: dock_server_connections uk_dsc_type_dep_start; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dock_server_connections
    ADD CONSTRAINT uk_dsc_type_dep_start UNIQUE (type, deployment_id, start_date_time);


--
-- Name: dss_fps_records uk_dss_fps_records; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dss_fps_records
    ADD CONSTRAINT uk_dss_fps_records UNIQUE (group_id);


--
-- Name: fli_dtpr_fingerprints uk_fli_dtpr_fingerprints; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.fli_dtpr_fingerprints
    ADD CONSTRAINT uk_fli_dtpr_fingerprints UNIQUE (dmp_fingerprint_record_id, sensor_type_id);


--
-- Name: geofence_points uk_geofence_points; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.geofence_points
    ADD CONSTRAINT uk_geofence_points UNIQUE (waypoint_plan_id, order_num);


--
-- Name: glider_enabled_proglets uk_glider_enabled_proglets; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_enabled_proglets
    ADD CONSTRAINT uk_glider_enabled_proglets UNIQUE (glider_id, proglet_name);


--
-- Name: glider_event_user_subscriptions uk_glider_event_user_subscriptions; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_event_user_subscriptions
    ADD CONSTRAINT uk_glider_event_user_subscriptions UNIQUE (user_id, glider_id, subscription_type, email_address);


--
-- Name: glider_file_uploads uk_glider_file_uploads; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_file_uploads
    ADD CONSTRAINT uk_glider_file_uploads UNIQUE (glider_id, folder, file_name);


--
-- Name: glider_installed_devices uk_glider_installed_devices; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_installed_devices
    ADD CONSTRAINT uk_glider_installed_devices UNIQUE (glider_id, device_name);


--
-- Name: glider_missed_connection_alerts uk_glider_missed_connection_alerts; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_missed_connection_alerts
    ADD CONSTRAINT uk_glider_missed_connection_alerts UNIQUE (prior_dock_server_connection_id);


--
-- Name: glider_script_assignments uk_glider_script_assignments_glider; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_script_assignments
    ADD CONSTRAINT uk_glider_script_assignments_glider UNIQUE (glider_id);


--
-- Name: glider_science_data_plot_generation_records uk_gsdpgr_glider; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_science_data_plot_generation_records
    ADD CONSTRAINT uk_gsdpgr_glider UNIQUE (glider_id);


--
-- Name: glider_science_data_plot_generation_settings uk_gsdpgs_glider; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_science_data_plot_generation_settings
    ADD CONSTRAINT uk_gsdpgs_glider UNIQUE (glider_id);


--
-- Name: gl_scr_pause_to_settings uk_gspts; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.gl_scr_pause_to_settings
    ADD CONSTRAINT uk_gspts UNIQUE (glider_id);


--
-- Name: glider_terminal_command_history_settings uk_gtchs_user; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_terminal_command_history_settings
    ADD CONSTRAINT uk_gtchs_user UNIQUE (user_id);


--
-- Name: hide_unselected_deployments_on_map_selection_settings uk_hide_unselected_deployments_on_map_selection_settings; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.hide_unselected_deployments_on_map_selection_settings
    ADD CONSTRAINT uk_hide_unselected_deployments_on_map_selection_settings UNIQUE (user_id);


--
-- Name: kmz_access_tokens uk_kat_import_date_time; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.kmz_access_tokens
    ADD CONSTRAINT uk_kat_import_date_time UNIQUE (access_token);


--
-- Name: kmz_access_tokens uk_kat_user; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.kmz_access_tokens
    ADD CONSTRAINT uk_kat_user UNIQUE (user_id);


--
-- Name: default_wms_layer_settings uk_kymeeabvrf58v3g3q7hjyy4i1; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.default_wms_layer_settings
    ADD CONSTRAINT uk_kymeeabvrf58v3g3q7hjyy4i1 UNIQUE (name);


--
-- Name: last_x_days_ad_me_settings uk_last_x_days_ad_me_settings; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.last_x_days_ad_me_settings
    ADD CONSTRAINT uk_last_x_days_ad_me_settings UNIQUE (user_id);


--
-- Name: last_x_days_dashboard_settings uk_last_x_days_dashboard_settings; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.last_x_days_dashboard_settings
    ADD CONSTRAINT uk_last_x_days_dashboard_settings UNIQUE (user_id);


--
-- Name: lts_sensor_settings uk_lts_sensor_settings; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.lts_sensor_settings
    ADD CONSTRAINT uk_lts_sensor_settings UNIQUE (glider_id, sensor_type_id);


--
-- Name: max_hours_between_callins_settings uk_max_hours_between_callins_settings; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.max_hours_between_callins_settings
    ADD CONSTRAINT uk_max_hours_between_callins_settings UNIQUE (deployment_id);


--
-- Name: masterdata_import_records uk_mir_import_date_time; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.masterdata_import_records
    ADD CONSTRAINT uk_mir_import_date_time UNIQUE (import_date_time);


--
-- Name: masterdata_import_records uk_mir_serial_number; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.masterdata_import_records
    ADD CONSTRAINT uk_mir_serial_number UNIQUE (serial_number);


--
-- Name: missing_cache_file_alerts uk_missing_cache_file_alerts; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.missing_cache_file_alerts
    ADD CONSTRAINT uk_missing_cache_file_alerts UNIQUE (cache_file_name, group_id);


--
-- Name: mission_execution_abort_alerts uk_mission_execution_abort_alerts; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_execution_abort_alerts
    ADD CONSTRAINT uk_mission_execution_abort_alerts UNIQUE (mission_execution_segment_id);


--
-- Name: mission_plan_assignments uk_mission_plan_assignments; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_plan_assignments
    ADD CONSTRAINT uk_mission_plan_assignments UNIQUE (deployment_id);


--
-- Name: mission_plans uk_mission_plans; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_plans
    ADD CONSTRAINT uk_mission_plans UNIQUE (name, group_id);


--
-- Name: mission_sensor_plans uk_mission_sensor_plans; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_sensor_plans
    ADD CONSTRAINT uk_mission_sensor_plans UNIQUE (name, group_id);


--
-- Name: modem_command_file_submissions uk_mod_cmd_fl_sub_mm; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.modem_command_file_submissions
    ADD CONSTRAINT uk_mod_cmd_fl_sub_mm UNIQUE (modem_mooring_id);


--
-- Name: modem_glider_data_sections uk_mod_gl_data_sec; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.modem_glider_data_sections
    ADD CONSTRAINT uk_mod_gl_data_sec UNIQUE (modem_mooring_id, glider_id, port, start_offset);


--
-- Name: modem_moorings uk_modem_moorings_name; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.modem_moorings
    ADD CONSTRAINT uk_modem_moorings_name UNIQUE (name);


--
-- Name: modem_moorings uk_modem_moorings_node_id; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.modem_moorings
    ADD CONSTRAINT uk_modem_moorings_node_id UNIQUE (node_id);


--
-- Name: default_map_tile_layer_settings uk_n26ovv32jqiaqc40t42bih1ga; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.default_map_tile_layer_settings
    ADD CONSTRAINT uk_n26ovv32jqiaqc40t42bih1ga UNIQUE (name);


--
-- Name: no_comms_sprs uk_no_comms_sprs; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.no_comms_sprs
    ADD CONSTRAINT uk_no_comms_sprs UNIQUE (surface_plan_id);


--
-- Name: non_ud_plot_types uk_non_ud_plot_types; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.non_ud_plot_types
    ADD CONSTRAINT uk_non_ud_plot_types UNIQUE (plot_name);


--
-- Name: non_ud_pt_dvds uk_non_ud_pt_dvds; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.non_ud_pt_dvds
    ADD CONSTRAINT uk_non_ud_pt_dvds UNIQUE (non_ud_pt_id, sensor_type_id);


--
-- Name: non_ud_pt_y_axes uk_non_ud_pt_y_axes; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.non_ud_pt_y_axes
    ADD CONSTRAINT uk_non_ud_pt_y_axes UNIQUE (non_ud_pt_id, units);


--
-- Name: user_wms_layer_settings uk_o32w303wsdlqf0m5mc8vf8l2o; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_wms_layer_settings
    ADD CONSTRAINT uk_o32w303wsdlqf0m5mc8vf8l2o UNIQUE (user_id, name);


--
-- Name: planned_waypoint_fingerprints uk_planned_waypoint_fingerprints; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.planned_waypoint_fingerprints
    ADD CONSTRAINT uk_planned_waypoint_fingerprints UNIQUE (dmp_fingerprint_record_id, waypoint_order_num);


--
-- Name: planned_waypoints uk_planned_waypoints; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.planned_waypoints
    ADD CONSTRAINT uk_planned_waypoints UNIQUE (waypoint_plan_id, waypoint_order_num);


--
-- Name: progress_of_assigned_waypoint_plans uk_poa_waypoint_plans; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.progress_of_assigned_waypoint_plans
    ADD CONSTRAINT uk_poa_waypoint_plans UNIQUE (deployment_id);


--
-- Name: pri_surface_plan_rule_fingerprints uk_pri_surface_plan_rule_fingerprints; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pri_surface_plan_rule_fingerprints
    ADD CONSTRAINT uk_pri_surface_plan_rule_fingerprints UNIQUE (dmp_fingerprint_record_id, priority);


--
-- Name: prioritizable_sprs uk_prioritizable_sprs_1; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prioritizable_sprs
    ADD CONSTRAINT uk_prioritizable_sprs_1 UNIQUE (surface_plan_id, utc_time);


--
-- Name: prioritizable_sprs uk_prioritizable_sprs_2; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prioritizable_sprs
    ADD CONSTRAINT uk_prioritizable_sprs_2 UNIQUE (surface_plan_id, every_secs_num_secs);


--
-- Name: prioritizable_sprs uk_prioritizable_sprs_3; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prioritizable_sprs
    ADD CONSTRAINT uk_prioritizable_sprs_3 UNIQUE (surface_plan_id, priority);


--
-- Name: processed_sensor_data_files uk_processed_sensor_data_files; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.processed_sensor_data_files
    ADD CONSTRAINT uk_processed_sensor_data_files UNIQUE (glider_id, on_disk_file_name);


--
-- Name: project_selection_settings uk_project_selection_settings; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.project_selection_settings
    ADD CONSTRAINT uk_project_selection_settings UNIQUE (user_id, project_id);


--
-- Name: users uk_r43af9ap4edm43mmtq01oddj6; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT uk_r43af9ap4edm43mmtq01oddj6 UNIQUE (username);


--
-- Name: restricted_glider_access_records uk_restricted_glider_access_records; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.restricted_glider_access_records
    ADD CONSTRAINT uk_restricted_glider_access_records UNIQUE (user_id, glider_id);


--
-- Name: sampling_plan_rule_fingerprints uk_sampling_plan_rule_fingerprints; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sampling_plan_rule_fingerprints
    ADD CONSTRAINT uk_sampling_plan_rule_fingerprints UNIQUE (dmp_fingerprint_record_id, sampling_sensor_type_id);


--
-- Name: sampling_plan_rules uk_sampling_plan_rules; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sampling_plan_rules
    ADD CONSTRAINT uk_sampling_plan_rules UNIQUE (sampling_plan_id, sampling_sensor_type_id);


--
-- Name: sampling_plans uk_sampling_plans; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sampling_plans
    ADD CONSTRAINT uk_sampling_plans UNIQUE (name, group_id);


--
-- Name: sci_dtpr_fingerprints uk_sci_dtpr_fingerprints; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sci_dtpr_fingerprints
    ADD CONSTRAINT uk_sci_dtpr_fingerprints UNIQUE (dmp_fingerprint_record_id, sensor_type_id);


--
-- Name: script_file_uploads uk_script_file_uploads; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.script_file_uploads
    ADD CONSTRAINT uk_script_file_uploads UNIQUE (group_id, file_name);


--
-- Name: sensor_data_file_samples uk_sensor_data_file_samples; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sensor_data_file_samples
    ADD CONSTRAINT uk_sensor_data_file_samples UNIQUE (glider_id, sensor_type_id, "time");


--
-- Name: sensor_data_files uk_sensor_data_files; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sensor_data_files
    ADD CONSTRAINT uk_sensor_data_files UNIQUE (glider_id, file_name, file_name_extension);


--
-- Name: sensor_sample_out_of_range_alerts uk_sensor_sample_out_of_range_alerts; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sensor_sample_out_of_range_alerts
    ADD CONSTRAINT uk_sensor_sample_out_of_range_alerts UNIQUE (surface_sensor_sample_id);


--
-- Name: shared_user_kmls uk_shared_user_kmls; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.shared_user_kmls
    ADD CONSTRAINT uk_shared_user_kmls UNIQUE (user_kml_id, shared_to_user_id);


--
-- Name: shared_user_markers uk_shared_user_markers; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.shared_user_markers
    ADD CONSTRAINT uk_shared_user_markers UNIQUE (user_marker_id, shared_to_user_id);


--
-- Name: show_depth_averaged_current_vectors_settings uk_show_dep_ave_curr_vect_settings; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.show_depth_averaged_current_vectors_settings
    ADD CONSTRAINT uk_show_dep_ave_curr_vect_settings UNIQUE (user_id);


--
-- Name: show_latest_glider_position_settings uk_show_latest_glider_position_settings; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.show_latest_glider_position_settings
    ADD CONSTRAINT uk_show_latest_glider_position_settings UNIQUE (user_id);


--
-- Name: show_main_menu_bar_settings uk_show_main_menu_bar_settings; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.show_main_menu_bar_settings
    ADD CONSTRAINT uk_show_main_menu_bar_settings UNIQUE (user_id);


--
-- Name: show_surface_movements_settings uk_show_surface_movements_settings; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.show_surface_movements_settings
    ADD CONSTRAINT uk_show_surface_movements_settings UNIQUE (user_id);


--
-- Name: sampling_sensor_types uk_sst_name; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sampling_sensor_types
    ADD CONSTRAINT uk_sst_name UNIQUE (name);


--
-- Name: sampling_sensor_types uk_sst_value; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sampling_sensor_types
    ADD CONSTRAINT uk_sst_value UNIQUE (value);


--
-- Name: surface_event_errors_alerts uk_surface_event_errors_alerts; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.surface_event_errors_alerts
    ADD CONSTRAINT uk_surface_event_errors_alerts UNIQUE (surface_event_id);


--
-- Name: surface_events uk_surface_events; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.surface_events
    ADD CONSTRAINT uk_surface_events UNIQUE (dock_server_connection_id);


--
-- Name: surface_movements uk_surface_movements; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.surface_movements
    ADD CONSTRAINT uk_surface_movements UNIQUE (dock_server_connection_id, creation_date_time);


--
-- Name: surface_plans uk_surface_plans; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.surface_plans
    ADD CONSTRAINT uk_surface_plans UNIQUE (name, group_id);


--
-- Name: surface_sensor_samples uk_surface_sensor_samples; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.surface_sensor_samples
    ADD CONSTRAINT uk_surface_sensor_samples UNIQUE (dock_server_connection_id, surface_sensor_type_id);


--
-- Name: transmitted_glider_file_archives uk_transmitted_glider_file_archives; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.transmitted_glider_file_archives
    ADD CONSTRAINT uk_transmitted_glider_file_archives UNIQUE (glider_id, archive_file_name);


--
-- Name: ud_plot_types uk_ud_plot_types; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ud_plot_types
    ADD CONSTRAINT uk_ud_plot_types UNIQUE (user_id, plot_name);


--
-- Name: ud_pt_dvds uk_ud_pt_dvds; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ud_pt_dvds
    ADD CONSTRAINT uk_ud_pt_dvds UNIQUE (ud_pt_id, sensor_type_id);


--
-- Name: ud_pt_y_axes uk_ud_pt_y_axes; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ud_pt_y_axes
    ADD CONSTRAINT uk_ud_pt_y_axes UNIQUE (ud_pt_id, units);


--
-- Name: user_glider_terminal_time_records uk_ugttr; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_glider_terminal_time_records
    ADD CONSTRAINT uk_ugttr UNIQUE (glider_id, user_id);


--
-- Name: user_map_tile_layer_setting_share_offerings uk_umtls_share_offerings; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_map_tile_layer_setting_share_offerings
    ADD CONSTRAINT uk_umtls_share_offerings UNIQUE (shared_to_user_id, umtls_id);


--
-- Name: unprocessed_sensor_data_files uk_unprocessed_sensor_data_files; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.unprocessed_sensor_data_files
    ADD CONSTRAINT uk_unprocessed_sensor_data_files UNIQUE (file_name, glider_id);


--
-- Name: unseen_deployment_log_notes uk_unseen_deployment_log_notes; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.unseen_deployment_log_notes
    ADD CONSTRAINT uk_unseen_deployment_log_notes UNIQUE (user_id, deployment_log_note_id);


--
-- Name: used_mission_files uk_used_mission_files_1; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.used_mission_files
    ADD CONSTRAINT uk_used_mission_files_1 UNIQUE (glider_id, tens_place_file_num);


--
-- Name: used_mission_files uk_used_mission_files_2; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.used_mission_files
    ADD CONSTRAINT uk_used_mission_files_2 UNIQUE (glider_id, mission_file_name);


--
-- Name: user_glider_sp_audio_ev_settings uk_user_glider_sp_audio_ev_settings; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_glider_sp_audio_ev_settings
    ADD CONSTRAINT uk_user_glider_sp_audio_ev_settings UNIQUE (user_id, glider_id, audio_event_type);


--
-- Name: user_group_role_associations uk_user_group_role_associations; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_group_role_associations
    ADD CONSTRAINT uk_user_group_role_associations UNIQUE (user_id, group_id, role_id);


--
-- Name: user_group_sp_audio_ev_settings uk_user_group_sp_audio_ev_settings; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_group_sp_audio_ev_settings
    ADD CONSTRAINT uk_user_group_sp_audio_ev_settings UNIQUE (user_id, group_id, audio_event_type);


--
-- Name: user_kmls uk_user_kmls_name; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_kmls
    ADD CONSTRAINT uk_user_kmls_name UNIQUE (user_id, name);


--
-- Name: user_layer_style_settings uk_user_layer_style_settings; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_layer_style_settings
    ADD CONSTRAINT uk_user_layer_style_settings UNIQUE (user_id);


--
-- Name: user_markers uk_user_markers_lat_lon; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_markers
    ADD CONSTRAINT uk_user_markers_lat_lon UNIQUE (user_id, lat, lon);


--
-- Name: user_markers uk_user_markers_name; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_markers
    ADD CONSTRAINT uk_user_markers_name UNIQUE (user_id, name);


--
-- Name: user_sensor_plot_type_share_offerings uk_uspt_share_offerings; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_sensor_plot_type_share_offerings
    ADD CONSTRAINT uk_uspt_share_offerings UNIQUE (shared_to_user_id, udpt_id);


--
-- Name: user_wms_layer_setting_share_offerings uk_uwls_share_offerings; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_wms_layer_setting_share_offerings
    ADD CONSTRAINT uk_uwls_share_offerings UNIQUE (shared_to_user_id, uwls_id);


--
-- Name: waypoint_plans uk_waypoint_plans; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.waypoint_plans
    ADD CONSTRAINT uk_waypoint_plans UNIQUE (name, group_id);


--
-- Name: yo_plans uk_yo_plans; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.yo_plans
    ADD CONSTRAINT uk_yo_plans UNIQUE (name, group_id);


--
-- Name: zmodem_transfers uk_zmodem_transfers; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.zmodem_transfers
    ADD CONSTRAINT uk_zmodem_transfers UNIQUE (dock_server_connection_id, file_name, start_date_time);


--
-- Name: unprocessed_sensor_data_files unprocessed_sensor_data_files_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.unprocessed_sensor_data_files
    ADD CONSTRAINT unprocessed_sensor_data_files_pkey PRIMARY KEY (id);


--
-- Name: unseen_deployment_log_notes unseen_deployment_log_notes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.unseen_deployment_log_notes
    ADD CONSTRAINT unseen_deployment_log_notes_pkey PRIMARY KEY (id);


--
-- Name: used_mission_files used_mission_files_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.used_mission_files
    ADD CONSTRAINT used_mission_files_pkey PRIMARY KEY (id);


--
-- Name: user_glider_sp_audio_ev_settings user_glider_sp_audio_ev_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_glider_sp_audio_ev_settings
    ADD CONSTRAINT user_glider_sp_audio_ev_settings_pkey PRIMARY KEY (id);


--
-- Name: user_glider_terminal_time_records user_glider_terminal_time_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_glider_terminal_time_records
    ADD CONSTRAINT user_glider_terminal_time_records_pkey PRIMARY KEY (id);


--
-- Name: user_group_role_associations user_group_role_associations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_group_role_associations
    ADD CONSTRAINT user_group_role_associations_pkey PRIMARY KEY (id);


--
-- Name: user_group_sp_audio_ev_settings user_group_sp_audio_ev_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_group_sp_audio_ev_settings
    ADD CONSTRAINT user_group_sp_audio_ev_settings_pkey PRIMARY KEY (id);


--
-- Name: user_kmls user_kmls_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_kmls
    ADD CONSTRAINT user_kmls_pkey PRIMARY KEY (id);


--
-- Name: user_layer_style_settings user_layer_style_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_layer_style_settings
    ADD CONSTRAINT user_layer_style_settings_pkey PRIMARY KEY (id);


--
-- Name: user_map_tile_layer_setting_share_offerings user_map_tile_layer_setting_share_offerings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_map_tile_layer_setting_share_offerings
    ADD CONSTRAINT user_map_tile_layer_setting_share_offerings_pkey PRIMARY KEY (id);


--
-- Name: user_map_tile_layer_settings user_map_tile_layer_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_map_tile_layer_settings
    ADD CONSTRAINT user_map_tile_layer_settings_pkey PRIMARY KEY (id);


--
-- Name: user_markers user_markers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_markers
    ADD CONSTRAINT user_markers_pkey PRIMARY KEY (id);


--
-- Name: user_sensor_plot_type_share_offerings user_sensor_plot_type_share_offerings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_sensor_plot_type_share_offerings
    ADD CONSTRAINT user_sensor_plot_type_share_offerings_pkey PRIMARY KEY (id);


--
-- Name: user_wms_layer_setting_share_offerings user_wms_layer_setting_share_offerings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_wms_layer_setting_share_offerings
    ADD CONSTRAINT user_wms_layer_setting_share_offerings_pkey PRIMARY KEY (id);


--
-- Name: user_wms_layer_settings user_wms_layer_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_wms_layer_settings
    ADD CONSTRAINT user_wms_layer_settings_pkey PRIMARY KEY (id);


--
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);


--
-- Name: waypoint_plans waypoint_plans_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.waypoint_plans
    ADD CONSTRAINT waypoint_plans_pkey PRIMARY KEY (id);


--
-- Name: wms_layer_setting_formats wms_layer_setting_formats_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.wms_layer_setting_formats
    ADD CONSTRAINT wms_layer_setting_formats_pkey PRIMARY KEY (id);


--
-- Name: yo_plans yo_plans_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.yo_plans
    ADD CONSTRAINT yo_plans_pkey PRIMARY KEY (id);


--
-- Name: zmodem_transfers zmodem_transfers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.zmodem_transfers
    ADD CONSTRAINT zmodem_transfers_pkey PRIMARY KEY (id);


--
-- Name: gep_sst_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX gep_sst_idx ON public.glider_enabled_proglets USING btree (start_sensor_type_id);


--
-- Name: sdf_glider_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX sdf_glider_idx ON public.sensor_data_files USING btree (glider_id);


--
-- Name: sdfs_glider_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX sdfs_glider_idx ON public.sensor_data_file_samples USING btree (glider_id);


--
-- Name: sdfs_sdf_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX sdfs_sdf_idx ON public.sensor_data_file_samples USING btree (sensor_data_file_id);


--
-- Name: sdfs_st_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX sdfs_st_idx ON public.sensor_data_file_samples USING btree (sensor_type_id);


--
-- Name: sst_sst_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX sst_sst_idx ON public.sampling_sensor_types USING btree (start_sensor_type_id);


--
-- Name: abort_plans abort_plans_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER abort_plans_delete_trigger BEFORE DELETE ON public.abort_plans FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: abort_plans abort_plans_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER abort_plans_insert_update_trigger BEFORE INSERT OR UPDATE ON public.abort_plans FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: admin_messages admin_messages_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER admin_messages_delete_trigger BEFORE DELETE ON public.admin_messages FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: admin_messages admin_messages_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER admin_messages_insert_update_trigger BEFORE INSERT OR UPDATE ON public.admin_messages FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: autoexec_sensor_settings autoexec_sensor_settings_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER autoexec_sensor_settings_delete_trigger BEFORE DELETE ON public.autoexec_sensor_settings FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: autoexec_sensor_settings autoexec_sensor_settings_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER autoexec_sensor_settings_insert_update_trigger BEFORE INSERT OR UPDATE ON public.autoexec_sensor_settings FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: core_service_offline_alerts core_service_offline_alerts_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER core_service_offline_alerts_delete_trigger BEFORE DELETE ON public.core_service_offline_alerts FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: core_service_offline_alerts core_service_offline_alerts_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER core_service_offline_alerts_insert_update_trigger BEFORE INSERT OR UPDATE ON public.core_service_offline_alerts FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: data_transmission_plans data_transmission_plans_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER data_transmission_plans_delete_trigger BEFORE DELETE ON public.data_transmission_plans FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: data_transmission_plans data_transmission_plans_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER data_transmission_plans_insert_update_trigger BEFORE INSERT OR UPDATE ON public.data_transmission_plans FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: default_script_group_assignments default_script_group_assignments_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER default_script_group_assignments_delete_trigger BEFORE DELETE ON public.default_script_group_assignments FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: default_script_group_assignments default_script_group_assignments_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER default_script_group_assignments_insert_update_trigger BEFORE INSERT OR UPDATE ON public.default_script_group_assignments FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: deployment_log_notes deployment_log_notes_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER deployment_log_notes_delete_trigger BEFORE DELETE ON public.deployment_log_notes FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: deployment_log_notes deployment_log_notes_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER deployment_log_notes_insert_update_trigger BEFORE INSERT OR UPDATE ON public.deployment_log_notes FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: disk_space_low_alerts disk_space_low_alerts_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER disk_space_low_alerts_delete_trigger BEFORE DELETE ON public.disk_space_low_alerts FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: disk_space_low_alerts disk_space_low_alerts_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER disk_space_low_alerts_insert_update_trigger BEFORE INSERT OR UPDATE ON public.disk_space_low_alerts FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: dock_server_connections dock_server_connections_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER dock_server_connections_delete_trigger BEFORE DELETE ON public.dock_server_connections FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: dock_server_connections dock_server_connections_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER dock_server_connections_insert_update_trigger BEFORE INSERT OR UPDATE ON public.dock_server_connections FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: dock_server_ports dock_server_ports_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER dock_server_ports_delete_trigger BEFORE DELETE ON public.dock_server_ports FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: dock_server_ports dock_server_ports_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER dock_server_ports_insert_update_trigger BEFORE INSERT OR UPDATE ON public.dock_server_ports FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: dss_fps_records dss_fps_records_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER dss_fps_records_delete_trigger BEFORE DELETE ON public.dss_fps_records FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: dss_fps_records dss_fps_records_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER dss_fps_records_insert_update_trigger BEFORE INSERT OR UPDATE ON public.dss_fps_records FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: glider_science_data_plot_generation_records gl_sci_data_plot_gen_records_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER gl_sci_data_plot_gen_records_insert_update_trigger BEFORE INSERT OR UPDATE ON public.glider_science_data_plot_generation_records FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: glider_science_data_plot_generation_settings gl_sci_data_plot_gen_settings_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER gl_sci_data_plot_gen_settings_insert_update_trigger BEFORE INSERT OR UPDATE ON public.glider_science_data_plot_generation_settings FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: gl_scr_pause_to_settings gl_scr_pause_to_settings_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER gl_scr_pause_to_settings_delete_trigger BEFORE DELETE ON public.gl_scr_pause_to_settings FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: gl_scr_pause_to_settings gl_scr_pause_to_settings_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER gl_scr_pause_to_settings_insert_update_trigger BEFORE INSERT OR UPDATE ON public.gl_scr_pause_to_settings FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: glider_dep_audit_events glider_dep_audit_events_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER glider_dep_audit_events_delete_trigger BEFORE DELETE ON public.glider_dep_audit_events FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: glider_dep_audit_events glider_dep_audit_events_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER glider_dep_audit_events_insert_update_trigger BEFORE INSERT OR UPDATE ON public.glider_dep_audit_events FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: glider_deployments glider_deployments_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER glider_deployments_delete_trigger BEFORE DELETE ON public.glider_deployments FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: glider_deployments glider_deployments_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER glider_deployments_insert_update_trigger BEFORE INSERT OR UPDATE ON public.glider_deployments FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: glider_enabled_proglets glider_enabled_proglets_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER glider_enabled_proglets_delete_trigger BEFORE DELETE ON public.glider_enabled_proglets FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: glider_enabled_proglets glider_enabled_proglets_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER glider_enabled_proglets_insert_update_trigger BEFORE INSERT OR UPDATE ON public.glider_enabled_proglets FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: glider_file_uploads glider_file_uploads_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER glider_file_uploads_delete_trigger BEFORE DELETE ON public.glider_file_uploads FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: glider_file_uploads glider_file_uploads_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER glider_file_uploads_insert_update_trigger BEFORE INSERT OR UPDATE ON public.glider_file_uploads FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: glider_installed_devices glider_installed_devices_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER glider_installed_devices_delete_trigger BEFORE DELETE ON public.glider_installed_devices FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: glider_installed_devices glider_installed_devices_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER glider_installed_devices_insert_update_trigger BEFORE INSERT OR UPDATE ON public.glider_installed_devices FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: glider_missed_connection_alerts glider_missed_connection_alerts_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER glider_missed_connection_alerts_delete_trigger BEFORE DELETE ON public.glider_missed_connection_alerts FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: glider_missed_connection_alerts glider_missed_connection_alerts_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER glider_missed_connection_alerts_insert_update_trigger BEFORE INSERT OR UPDATE ON public.glider_missed_connection_alerts FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: glider_outside_geofence_alerts glider_outside_geofence_alerts_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER glider_outside_geofence_alerts_delete_trigger BEFORE DELETE ON public.glider_outside_geofence_alerts FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: glider_outside_geofence_alerts glider_outside_geofence_alerts_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER glider_outside_geofence_alerts_insert_update_trigger BEFORE INSERT OR UPDATE ON public.glider_outside_geofence_alerts FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: glider_script_assignments glider_script_assignments_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER glider_script_assignments_delete_trigger BEFORE DELETE ON public.glider_script_assignments FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: glider_script_assignments glider_script_assignments_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER glider_script_assignments_insert_update_trigger BEFORE INSERT OR UPDATE ON public.glider_script_assignments FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: glider_started_initial_mission_alerts glider_started_initial_mission_alerts_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER glider_started_initial_mission_alerts_delete_trigger BEFORE DELETE ON public.glider_started_initial_mission_alerts FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: glider_started_initial_mission_alerts glider_started_initial_mission_alerts_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER glider_started_initial_mission_alerts_insert_update_trigger BEFORE INSERT OR UPDATE ON public.glider_started_initial_mission_alerts FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: glider_started_last_gasp_mission_alerts glider_started_last_gasp_mission_alerts_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER glider_started_last_gasp_mission_alerts_delete_trigger BEFORE DELETE ON public.glider_started_last_gasp_mission_alerts FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: glider_started_last_gasp_mission_alerts glider_started_last_gasp_mission_alerts_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER glider_started_last_gasp_mission_alerts_insert_update_trigger BEFORE INSERT OR UPDATE ON public.glider_started_last_gasp_mission_alerts FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: glider_states glider_states_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER glider_states_delete_trigger BEFORE DELETE ON public.glider_states FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: glider_states glider_states_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER glider_states_insert_update_trigger BEFORE INSERT OR UPDATE ON public.glider_states FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: gliders gliders_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER gliders_delete_trigger BEFORE DELETE ON public.gliders FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: gliders gliders_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER gliders_insert_update_trigger BEFORE INSERT OR UPDATE ON public.gliders FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: groups groups_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER groups_delete_trigger BEFORE DELETE ON public.groups FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: groups groups_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER groups_insert_update_trigger BEFORE INSERT OR UPDATE ON public.groups FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: lts_sensor_settings lts_sensor_settings_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER lts_sensor_settings_delete_trigger BEFORE DELETE ON public.lts_sensor_settings FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: lts_sensor_settings lts_sensor_settings_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER lts_sensor_settings_insert_update_trigger BEFORE INSERT OR UPDATE ON public.lts_sensor_settings FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: max_hours_between_callins_settings max_hours_between_callins_settings_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER max_hours_between_callins_settings_delete_trigger BEFORE DELETE ON public.max_hours_between_callins_settings FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: max_hours_between_callins_settings max_hours_between_callins_settings_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER max_hours_between_callins_settings_insert_update_trigger BEFORE INSERT OR UPDATE ON public.max_hours_between_callins_settings FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: missing_cache_file_alerts missing_cache_file_alerts_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER missing_cache_file_alerts_delete_trigger BEFORE DELETE ON public.missing_cache_file_alerts FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: missing_cache_file_alerts missing_cache_file_alerts_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER missing_cache_file_alerts_insert_update_trigger BEFORE INSERT OR UPDATE ON public.missing_cache_file_alerts FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: mission_execution_abort_alerts mission_execution_abort_alerts_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER mission_execution_abort_alerts_delete_trigger BEFORE DELETE ON public.mission_execution_abort_alerts FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: mission_execution_abort_alerts mission_execution_abort_alerts_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER mission_execution_abort_alerts_insert_update_trigger BEFORE INSERT OR UPDATE ON public.mission_execution_abort_alerts FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: mission_execution_segments mission_execution_segments_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER mission_execution_segments_delete_trigger BEFORE DELETE ON public.mission_execution_segments FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: mission_execution_segments mission_execution_segments_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER mission_execution_segments_insert_update_trigger BEFORE INSERT OR UPDATE ON public.mission_execution_segments FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: mission_executions mission_executions_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER mission_executions_delete_trigger BEFORE DELETE ON public.mission_executions FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: mission_executions mission_executions_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER mission_executions_insert_update_trigger BEFORE INSERT OR UPDATE ON public.mission_executions FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: mission_plan_assignments mission_plan_assignments_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER mission_plan_assignments_delete_trigger BEFORE DELETE ON public.mission_plan_assignments FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: mission_plan_assignments mission_plan_assignments_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER mission_plan_assignments_insert_update_trigger BEFORE INSERT OR UPDATE ON public.mission_plan_assignments FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: mission_plans mission_plans_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER mission_plans_delete_trigger BEFORE DELETE ON public.mission_plans FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: mission_plans mission_plans_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER mission_plans_insert_update_trigger BEFORE INSERT OR UPDATE ON public.mission_plans FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: mission_sensor_plans mission_sensor_plans_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER mission_sensor_plans_delete_trigger BEFORE DELETE ON public.mission_sensor_plans FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: mission_sensor_plans mission_sensor_plans_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER mission_sensor_plans_insert_update_trigger BEFORE INSERT OR UPDATE ON public.mission_sensor_plans FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: out_of_band_abort_alerts out_of_band_abort_alerts_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER out_of_band_abort_alerts_delete_trigger BEFORE DELETE ON public.out_of_band_abort_alerts FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: out_of_band_abort_alerts out_of_band_abort_alerts_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER out_of_band_abort_alerts_insert_update_trigger BEFORE INSERT OR UPDATE ON public.out_of_band_abort_alerts FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: port_command_submissions port_command_submissions_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER port_command_submissions_delete_trigger BEFORE DELETE ON public.port_command_submissions FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: port_command_submissions port_command_submissions_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER port_command_submissions_insert_update_trigger BEFORE INSERT OR UPDATE ON public.port_command_submissions FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: progress_of_assigned_waypoint_plans progress_of_assigned_waypoint_plans_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER progress_of_assigned_waypoint_plans_delete_trigger BEFORE DELETE ON public.progress_of_assigned_waypoint_plans FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: progress_of_assigned_waypoint_plans progress_of_assigned_waypoint_plans_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER progress_of_assigned_waypoint_plans_insert_update_trigger BEFORE INSERT OR UPDATE ON public.progress_of_assigned_waypoint_plans FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: sampling_plans sampling_plans_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER sampling_plans_delete_trigger BEFORE DELETE ON public.sampling_plans FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: sampling_plans sampling_plans_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER sampling_plans_insert_update_trigger BEFORE INSERT OR UPDATE ON public.sampling_plans FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: glider_science_data_plot_generation_records sci_gl_data_plot_records_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER sci_gl_data_plot_records_delete_trigger BEFORE DELETE ON public.glider_science_data_plot_generation_records FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: glider_science_data_plot_generation_settings sci_gl_data_plot_settings_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER sci_gl_data_plot_settings_delete_trigger BEFORE DELETE ON public.glider_science_data_plot_generation_settings FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: script_file_uploads script_file_uploads_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER script_file_uploads_delete_trigger BEFORE DELETE ON public.script_file_uploads FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: script_file_uploads script_file_uploads_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER script_file_uploads_insert_update_trigger BEFORE INSERT OR UPDATE ON public.script_file_uploads FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: sensor_data_files sensor_data_files_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER sensor_data_files_insert_update_trigger BEFORE INSERT OR UPDATE ON public.sensor_data_files FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: sensor_sample_out_of_range_alerts sensor_sample_out_of_range_alerts_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER sensor_sample_out_of_range_alerts_delete_trigger BEFORE DELETE ON public.sensor_sample_out_of_range_alerts FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: sensor_sample_out_of_range_alerts sensor_sample_out_of_range_alerts_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER sensor_sample_out_of_range_alerts_insert_update_trigger BEFORE INSERT OR UPDATE ON public.sensor_sample_out_of_range_alerts FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: surface_event_errors_alerts surface_event_errors_alerts_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER surface_event_errors_alerts_delete_trigger BEFORE DELETE ON public.surface_event_errors_alerts FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: surface_event_errors_alerts surface_event_errors_alerts_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER surface_event_errors_alerts_insert_update_trigger BEFORE INSERT OR UPDATE ON public.surface_event_errors_alerts FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: surface_events surface_events_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER surface_events_delete_trigger BEFORE DELETE ON public.surface_events FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: surface_events surface_events_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER surface_events_insert_update_trigger BEFORE INSERT OR UPDATE ON public.surface_events FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: surface_movements surface_movements_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER surface_movements_delete_trigger BEFORE DELETE ON public.surface_movements FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: surface_movements surface_movements_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER surface_movements_insert_update_trigger BEFORE INSERT OR UPDATE ON public.surface_movements FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: surface_plans surface_plans_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER surface_plans_delete_trigger BEFORE DELETE ON public.surface_plans FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: surface_plans surface_plans_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER surface_plans_insert_update_trigger BEFORE INSERT OR UPDATE ON public.surface_plans FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: surface_sensor_samples surface_sensor_samples_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER surface_sensor_samples_delete_trigger BEFORE DELETE ON public.surface_sensor_samples FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: surface_sensor_samples surface_sensor_samples_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER surface_sensor_samples_insert_update_trigger BEFORE INSERT OR UPDATE ON public.surface_sensor_samples FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: unprocessed_sensor_data_files unprocessed_sensor_data_files_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER unprocessed_sensor_data_files_delete_trigger BEFORE DELETE ON public.unprocessed_sensor_data_files FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: unprocessed_sensor_data_files unprocessed_sensor_data_files_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER unprocessed_sensor_data_files_insert_update_trigger BEFORE INSERT OR UPDATE ON public.unprocessed_sensor_data_files FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: unseen_deployment_log_notes unseen_deployment_log_notes_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER unseen_deployment_log_notes_delete_trigger BEFORE DELETE ON public.unseen_deployment_log_notes FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: unseen_deployment_log_notes unseen_deployment_log_notes_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER unseen_deployment_log_notes_insert_update_trigger BEFORE INSERT OR UPDATE ON public.unseen_deployment_log_notes FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: user_glider_terminal_time_records user_glider_terminal_time_records_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER user_glider_terminal_time_records_delete_trigger BEFORE DELETE ON public.user_glider_terminal_time_records FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: user_glider_terminal_time_records user_glider_terminal_time_records_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER user_glider_terminal_time_records_insert_update_trigger BEFORE INSERT OR UPDATE ON public.user_glider_terminal_time_records FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: users users_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER users_delete_trigger BEFORE DELETE ON public.users FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: users users_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER users_insert_update_trigger BEFORE INSERT OR UPDATE ON public.users FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: waypoint_plans waypoint_plans_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER waypoint_plans_delete_trigger BEFORE DELETE ON public.waypoint_plans FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: waypoint_plans waypoint_plans_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER waypoint_plans_insert_update_trigger BEFORE INSERT OR UPDATE ON public.waypoint_plans FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: yo_plans yo_plans_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER yo_plans_delete_trigger BEFORE DELETE ON public.yo_plans FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: yo_plans yo_plans_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER yo_plans_insert_update_trigger BEFORE INSERT OR UPDATE ON public.yo_plans FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: zmodem_transfers zmodem_transfers_delete_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER zmodem_transfers_delete_trigger BEFORE DELETE ON public.zmodem_transfers FOR EACH ROW EXECUTE FUNCTION public.notify_delete_trigger();


--
-- Name: zmodem_transfers zmodem_transfers_insert_update_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER zmodem_transfers_insert_update_trigger BEFORE INSERT OR UPDATE ON public.zmodem_transfers FOR EACH ROW EXECUTE FUNCTION public.notify_insert_update_trigger();


--
-- Name: mission_executions fk_26sp80f4klbfggv6s14wcnbey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_executions
    ADD CONSTRAINT fk_26sp80f4klbfggv6s14wcnbey FOREIGN KEY (deployment_id) REFERENCES public.glider_deployments(id);


--
-- Name: sensor_sample_out_of_range_alerts fk_39qwlho1xjaimj16371c6t1r4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sensor_sample_out_of_range_alerts
    ADD CONSTRAINT fk_39qwlho1xjaimj16371c6t1r4 FOREIGN KEY (surface_sensor_sample_id) REFERENCES public.surface_sensor_samples(id);


--
-- Name: glider_specific_surface_sensor_threshold_settings fk_45mgh6h521i9luntv8rk8insc; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_specific_surface_sensor_threshold_settings
    ADD CONSTRAINT fk_45mgh6h521i9luntv8rk8insc FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: glider_specific_surface_sensor_threshold_settings fk_5v6knf7d1muphoybuir43i2c8; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_specific_surface_sensor_threshold_settings
    ADD CONSTRAINT fk_5v6knf7d1muphoybuir43i2c8 FOREIGN KEY (surface_sensor_type_id) REFERENCES public.sensor_types(id);


--
-- Name: user_wms_layer_settings fk_87ewvad3dkqh03wke6ddaq9pp; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_wms_layer_settings
    ADD CONSTRAINT fk_87ewvad3dkqh03wke6ddaq9pp FOREIGN KEY (format_id) REFERENCES public.wms_layer_setting_formats(id);


--
-- Name: user_map_tile_layer_settings fk_8q7b663vmh754vtg5r9j8btq9; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_map_tile_layer_settings
    ADD CONSTRAINT fk_8q7b663vmh754vtg5r9j8btq9 FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: glider_deployments fk_9gcx8jplhtsyb25g9hg0e84u0; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_deployments
    ADD CONSTRAINT fk_9gcx8jplhtsyb25g9hg0e84u0 FOREIGN KEY (project_id) REFERENCES public.projects(id);


--
-- Name: abort_plans fk_abort_plans_group; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.abort_plans
    ADD CONSTRAINT fk_abort_plans_group FOREIGN KEY (group_id) REFERENCES public.groups(id);


--
-- Name: ad_details_user_customizations fk_ad_details_user_customizations_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ad_details_user_customizations
    ADD CONSTRAINT fk_ad_details_user_customizations_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: addv_options_states fk_addv_os_glider; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.addv_options_states
    ADD CONSTRAINT fk_addv_os_glider FOREIGN KEY (glider_deployment_id) REFERENCES public.glider_deployments(id);


--
-- Name: addv_options_states fk_addv_os_non_ud_pt; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.addv_options_states
    ADD CONSTRAINT fk_addv_os_non_ud_pt FOREIGN KEY (selected_non_ud_pt_id) REFERENCES public.non_ud_plot_types(id);


--
-- Name: addv_options_states fk_addv_os_ud_pt; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.addv_options_states
    ADD CONSTRAINT fk_addv_os_ud_pt FOREIGN KEY (selected_ud_pt_id) REFERENCES public.ud_plot_types(id);


--
-- Name: addv_options_states fk_addv_os_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.addv_options_states
    ADD CONSTRAINT fk_addv_os_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: addv_pt_sensor_viz_settings fk_addv_ptsvs_options_state; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.addv_pt_sensor_viz_settings
    ADD CONSTRAINT fk_addv_ptsvs_options_state FOREIGN KEY (addv_options_state_id) REFERENCES public.addv_options_states(id);


--
-- Name: addv_pt_sensor_viz_settings fk_addv_ptsvs_sensor_type; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.addv_pt_sensor_viz_settings
    ADD CONSTRAINT fk_addv_ptsvs_sensor_type FOREIGN KEY (sensor_type_id) REFERENCES public.sensor_types(id);


--
-- Name: addv_sensor_selection_settings fk_addv_sss_options_state; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.addv_sensor_selection_settings
    ADD CONSTRAINT fk_addv_sss_options_state FOREIGN KEY (addv_options_state_id) REFERENCES public.addv_options_states(id);


--
-- Name: addv_sensor_selection_settings fk_addv_sss_sensor_type; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.addv_sensor_selection_settings
    ADD CONSTRAINT fk_addv_sss_sensor_type FOREIGN KEY (sensor_type_id) REFERENCES public.sensor_types(id);


--
-- Name: api_keys fk_ak_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.api_keys
    ADD CONSTRAINT fk_ak_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: autoexec_sensor_settings fk_autoexec_ss_glider; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.autoexec_sensor_settings
    ADD CONSTRAINT fk_autoexec_ss_glider FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: autoexec_sensor_settings fk_autoexec_ss_sensor_type; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.autoexec_sensor_settings
    ADD CONSTRAINT fk_autoexec_ss_sensor_type FOREIGN KEY (sensor_type_id) REFERENCES public.sensor_types(id);


--
-- Name: user_wms_layer_settings fk_cbs3lusj2pd73egh08iv9ml71; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_wms_layer_settings
    ADD CONSTRAINT fk_cbs3lusj2pd73egh08iv9ml71 FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: default_wms_layer_settings fk_d9ra2f0p1wqw1jv45bj0cv4kj; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.default_wms_layer_settings
    ADD CONSTRAINT fk_d9ra2f0p1wqw1jv45bj0cv4kj FOREIGN KEY (format_id) REFERENCES public.wms_layer_setting_formats(id);


--
-- Name: dashboard_group_selection_settings fk_dash_group_selection_settings_group; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dashboard_group_selection_settings
    ADD CONSTRAINT fk_dash_group_selection_settings_group FOREIGN KEY (group_id) REFERENCES public.groups(id);


--
-- Name: dashboard_group_selection_settings fk_dash_group_selection_settings_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dashboard_group_selection_settings
    ADD CONSTRAINT fk_dash_group_selection_settings_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: data_transmission_plan_rules fk_data_transmission_plan_rules_dcp; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.data_transmission_plan_rules
    ADD CONSTRAINT fk_data_transmission_plan_rules_dcp FOREIGN KEY (data_transmission_plan_id) REFERENCES public.data_transmission_plans(id);


--
-- Name: data_transmission_plan_rules fk_data_transmission_plan_rules_st; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.data_transmission_plan_rules
    ADD CONSTRAINT fk_data_transmission_plan_rules_st FOREIGN KEY (sensor_type_id) REFERENCES public.sensor_types(id);


--
-- Name: data_transmission_plans fk_data_transmission_plans_group; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.data_transmission_plans
    ADD CONSTRAINT fk_data_transmission_plans_group FOREIGN KEY (group_id) REFERENCES public.groups(id);


--
-- Name: default_script_group_assignments fk_default_script_group_assignments; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.default_script_group_assignments
    ADD CONSTRAINT fk_default_script_group_assignments FOREIGN KEY (group_id) REFERENCES public.groups(id);


--
-- Name: deployment_specific_ordered_sensor_types fk_deployment_specific_ordered_sensor_types_deployment; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.deployment_specific_ordered_sensor_types
    ADD CONSTRAINT fk_deployment_specific_ordered_sensor_types_deployment FOREIGN KEY (deployment_id) REFERENCES public.glider_deployments(id);


--
-- Name: deployment_specific_ordered_sensor_types fk_deployment_specific_ordered_sensor_types_sensor_type; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.deployment_specific_ordered_sensor_types
    ADD CONSTRAINT fk_deployment_specific_ordered_sensor_types_sensor_type FOREIGN KEY (sensor_type_id) REFERENCES public.sensor_types(id);


--
-- Name: deployment_specific_ordered_sensor_types fk_deployment_specific_ordered_sensor_types_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.deployment_specific_ordered_sensor_types
    ADD CONSTRAINT fk_deployment_specific_ordered_sensor_types_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: deployment_surface_sensor_types fk_deployment_surface_sensor_types_deployment; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.deployment_surface_sensor_types
    ADD CONSTRAINT fk_deployment_surface_sensor_types_deployment FOREIGN KEY (deployment_id) REFERENCES public.glider_deployments(id);


--
-- Name: deployment_surface_sensor_types fk_deployment_surface_sensor_types_surface_sensor_type; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.deployment_surface_sensor_types
    ADD CONSTRAINT fk_deployment_surface_sensor_types_surface_sensor_type FOREIGN KEY (surface_sensor_type_id) REFERENCES public.sensor_types(id);


--
-- Name: depth_averaged_current_vectors fk_depth_ave_current_vectors_surface_event; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.depth_averaged_current_vectors
    ADD CONSTRAINT fk_depth_ave_current_vectors_surface_event FOREIGN KEY (surface_event_id) REFERENCES public.surface_events(id);


--
-- Name: depth_averaged_current_vectors fk_depth_ave_current_vectors_water_vx; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.depth_averaged_current_vectors
    ADD CONSTRAINT fk_depth_ave_current_vectors_water_vx FOREIGN KEY (water_vx_surface_sensor_sample_id) REFERENCES public.surface_sensor_samples(id);


--
-- Name: depth_averaged_current_vectors fk_depth_ave_current_vectors_water_vy; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.depth_averaged_current_vectors
    ADD CONSTRAINT fk_depth_ave_current_vectors_water_vy FOREIGN KEY (water_vy_surface_sensor_sample_id) REFERENCES public.surface_sensor_samples(id);


--
-- Name: dep_miss_plan_fingerprints fk_dmp_fingerprints_deployment; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dep_miss_plan_fingerprints
    ADD CONSTRAINT fk_dmp_fingerprints_deployment FOREIGN KEY (deployment_id) REFERENCES public.glider_deployments(id);


--
-- Name: surface_events fk_do7ietbh9jpshq9jqsrso5amt; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.surface_events
    ADD CONSTRAINT fk_do7ietbh9jpshq9jqsrso5amt FOREIGN KEY (dock_server_connection_id) REFERENCES public.dock_server_connections(id);


--
-- Name: dock_server_connections fk_dock_server_connections_dock_server_port; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dock_server_connections
    ADD CONSTRAINT fk_dock_server_connections_dock_server_port FOREIGN KEY (dock_server_port_id) REFERENCES public.dock_server_ports(id);


--
-- Name: dss_fps_records fk_dss_fps_records_group; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dss_fps_records
    ADD CONSTRAINT fk_dss_fps_records_group FOREIGN KEY (group_id) REFERENCES public.groups(id);


--
-- Name: surface_sensor_samples fk_dwvmobjhh8j6niyd5mcbxregc; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.surface_sensor_samples
    ADD CONSTRAINT fk_dwvmobjhh8j6niyd5mcbxregc FOREIGN KEY (surface_sensor_type_id) REFERENCES public.sensor_types(id);


--
-- Name: projects fk_ed6y3ya1hvneqq3j3g7yimdco; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.projects
    ADD CONSTRAINT fk_ed6y3ya1hvneqq3j3g7yimdco FOREIGN KEY (group_id) REFERENCES public.groups(id);


--
-- Name: glider_deployments fk_evh96bsl99e1lyu6f1ylyvu9o; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_deployments
    ADD CONSTRAINT fk_evh96bsl99e1lyu6f1ylyvu9o FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: fli_dtpr_fingerprints fk_fli_dtpr_fingerprints_dmpf; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.fli_dtpr_fingerprints
    ADD CONSTRAINT fk_fli_dtpr_fingerprints_dmpf FOREIGN KEY (dmp_fingerprint_record_id) REFERENCES public.dep_miss_plan_fingerprints(id);


--
-- Name: fli_dtpr_fingerprints fk_fli_dtpr_fingerprints_st; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.fli_dtpr_fingerprints
    ADD CONSTRAINT fk_fli_dtpr_fingerprints_st FOREIGN KEY (sensor_type_id) REFERENCES public.sensor_types(id);


--
-- Name: geofence_points fk_geofence_points_wp; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.geofence_points
    ADD CONSTRAINT fk_geofence_points_wp FOREIGN KEY (waypoint_plan_id) REFERENCES public.waypoint_plans(id);


--
-- Name: glider_enabled_proglets fk_gep_glider; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_enabled_proglets
    ADD CONSTRAINT fk_gep_glider FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: glider_enabled_proglets fk_gep_start_sensor_type; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_enabled_proglets
    ADD CONSTRAINT fk_gep_start_sensor_type FOREIGN KEY (start_sensor_type_id) REFERENCES public.sensor_types(id);


--
-- Name: glider_installed_devices fk_gid_glider; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_installed_devices
    ADD CONSTRAINT fk_gid_glider FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: glider_dep_audit_events fk_glider_dep_audit_events_deployment; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_dep_audit_events
    ADD CONSTRAINT fk_glider_dep_audit_events_deployment FOREIGN KEY (deployment_id) REFERENCES public.glider_deployments(id);


--
-- Name: glider_dialogs fk_glider_dialogs_connection; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_dialogs
    ADD CONSTRAINT fk_glider_dialogs_connection FOREIGN KEY (dock_server_connection_id) REFERENCES public.dock_server_connections(id);


--
-- Name: glider_event_user_subscriptions fk_glider_event_user_subscriptions_glider; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_event_user_subscriptions
    ADD CONSTRAINT fk_glider_event_user_subscriptions_glider FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: glider_event_user_subscriptions fk_glider_event_user_subscriptions_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_event_user_subscriptions
    ADD CONSTRAINT fk_glider_event_user_subscriptions_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: glider_file_uploads fk_glider_file_uploads_glider; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_file_uploads
    ADD CONSTRAINT fk_glider_file_uploads_glider FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: glider_missed_connection_alerts fk_glider_missed_connection_alerts_connection; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_missed_connection_alerts
    ADD CONSTRAINT fk_glider_missed_connection_alerts_connection FOREIGN KEY (prior_dock_server_connection_id) REFERENCES public.dock_server_connections(id);


--
-- Name: glider_outside_geofence_alerts fk_glider_outside_geofence_alerts_deployment; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_outside_geofence_alerts
    ADD CONSTRAINT fk_glider_outside_geofence_alerts_deployment FOREIGN KEY (glider_deployment_id) REFERENCES public.glider_deployments(id);


--
-- Name: glider_script_assignments fk_glider_script_assignments_glider; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_script_assignments
    ADD CONSTRAINT fk_glider_script_assignments_glider FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: glider_started_initial_mission_alerts fk_glider_started_initial_mission_alerts_glider_deployment; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_started_initial_mission_alerts
    ADD CONSTRAINT fk_glider_started_initial_mission_alerts_glider_deployment FOREIGN KEY (glider_deployment_id) REFERENCES public.glider_deployments(id);


--
-- Name: glider_started_last_gasp_mission_alerts fk_glider_started_last_gasp_mission_alerts_glider_deployment; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_started_last_gasp_mission_alerts
    ADD CONSTRAINT fk_glider_started_last_gasp_mission_alerts_glider_deployment FOREIGN KEY (glider_deployment_id) REFERENCES public.glider_deployments(id);


--
-- Name: glider_states fk_glider_states_glider; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_states
    ADD CONSTRAINT fk_glider_states_glider FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: gl_scr_pause_to_settings fk_gspts_glider; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.gl_scr_pause_to_settings
    ADD CONSTRAINT fk_gspts_glider FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: glider_terminal_command_history_settings fk_gtchs_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_terminal_command_history_settings
    ADD CONSTRAINT fk_gtchs_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: mission_execution_segments fk_hc7fsbvdv0vgof18sglfmkax9; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_execution_segments
    ADD CONSTRAINT fk_hc7fsbvdv0vgof18sglfmkax9 FOREIGN KEY (mission_execution_id) REFERENCES public.mission_executions(id);


--
-- Name: hide_unselected_deployments_on_map_selection_settings fk_hide_unselected_deployments_on_map_selection_settings_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.hide_unselected_deployments_on_map_selection_settings
    ADD CONSTRAINT fk_hide_unselected_deployments_on_map_selection_settings_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: gliders fk_jj8qvjjemhyjwpcp5ecujokas; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.gliders
    ADD CONSTRAINT fk_jj8qvjjemhyjwpcp5ecujokas FOREIGN KEY (group_id) REFERENCES public.groups(id);


--
-- Name: kmz_access_tokens fk_kat_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.kmz_access_tokens
    ADD CONSTRAINT fk_kat_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: last_x_days_ad_me_settings fk_last_x_days_ad_me_settings_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.last_x_days_ad_me_settings
    ADD CONSTRAINT fk_last_x_days_ad_me_settings_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: last_x_days_dashboard_settings fk_last_x_days_dashboard_settings_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.last_x_days_dashboard_settings
    ADD CONSTRAINT fk_last_x_days_dashboard_settings_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: lts_sensor_settings fk_lts_ss_glider; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.lts_sensor_settings
    ADD CONSTRAINT fk_lts_ss_glider FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: lts_sensor_settings fk_lts_ss_sensor_type; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.lts_sensor_settings
    ADD CONSTRAINT fk_lts_ss_sensor_type FOREIGN KEY (sensor_type_id) REFERENCES public.sensor_types(id);


--
-- Name: max_hours_between_callins_settings fk_max_hours_between_callins_settings_deployment; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.max_hours_between_callins_settings
    ADD CONSTRAINT fk_max_hours_between_callins_settings_deployment FOREIGN KEY (deployment_id) REFERENCES public.glider_deployments(id);


--
-- Name: missing_cache_file_alerts fk_mcfa_group; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.missing_cache_file_alerts
    ADD CONSTRAINT fk_mcfa_group FOREIGN KEY (group_id) REFERENCES public.groups(id);


--
-- Name: mission_execution_abort_alerts fk_mission_execution_abort_alerts_mission_execution_segment; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_execution_abort_alerts
    ADD CONSTRAINT fk_mission_execution_abort_alerts_mission_execution_segment FOREIGN KEY (mission_execution_segment_id) REFERENCES public.mission_execution_segments(id);


--
-- Name: mission_plans fk_mission_plans_abort_plan; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_plans
    ADD CONSTRAINT fk_mission_plans_abort_plan FOREIGN KEY (abort_plan_id) REFERENCES public.abort_plans(id);


--
-- Name: mission_plans fk_mission_plans_data_transmission_plan; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_plans
    ADD CONSTRAINT fk_mission_plans_data_transmission_plan FOREIGN KEY (data_transmission_plan_id) REFERENCES public.data_transmission_plans(id);


--
-- Name: mission_plans fk_mission_plans_group; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_plans
    ADD CONSTRAINT fk_mission_plans_group FOREIGN KEY (group_id) REFERENCES public.groups(id);


--
-- Name: mission_plans fk_mission_plans_ms_plan; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_plans
    ADD CONSTRAINT fk_mission_plans_ms_plan FOREIGN KEY (mission_sensor_plan_id) REFERENCES public.mission_sensor_plans(id);


--
-- Name: mission_plans fk_mission_plans_sampling_plan; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_plans
    ADD CONSTRAINT fk_mission_plans_sampling_plan FOREIGN KEY (sampling_plan_id) REFERENCES public.sampling_plans(id);


--
-- Name: mission_plans fk_mission_plans_surface_plan; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_plans
    ADD CONSTRAINT fk_mission_plans_surface_plan FOREIGN KEY (surface_plan_id) REFERENCES public.surface_plans(id);


--
-- Name: mission_plans fk_mission_plans_waypoint_plan; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_plans
    ADD CONSTRAINT fk_mission_plans_waypoint_plan FOREIGN KEY (waypoint_plan_id) REFERENCES public.waypoint_plans(id);


--
-- Name: mission_plans fk_mission_plans_yo_plan; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_plans
    ADD CONSTRAINT fk_mission_plans_yo_plan FOREIGN KEY (yo_plan_id) REFERENCES public.yo_plans(id);


--
-- Name: mission_sensor_plans fk_mission_sensor_plans_group; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_sensor_plans
    ADD CONSTRAINT fk_mission_sensor_plans_group FOREIGN KEY (group_id) REFERENCES public.groups(id);


--
-- Name: modem_command_file_submissions fk_mod_cmd_fl_sub_mm; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.modem_command_file_submissions
    ADD CONSTRAINT fk_mod_cmd_fl_sub_mm FOREIGN KEY (modem_mooring_id) REFERENCES public.modem_moorings(id);


--
-- Name: modem_directive_audit_records fk_mod_dir_aud_rec_gl; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.modem_directive_audit_records
    ADD CONSTRAINT fk_mod_dir_aud_rec_gl FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: modem_directive_audit_records fk_mod_dir_aud_rec_mm; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.modem_directive_audit_records
    ADD CONSTRAINT fk_mod_dir_aud_rec_mm FOREIGN KEY (modem_mooring_id) REFERENCES public.modem_moorings(id);


--
-- Name: modem_glider_data_sections fk_mod_gl_data_sec_gl; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.modem_glider_data_sections
    ADD CONSTRAINT fk_mod_gl_data_sec_gl FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: modem_glider_data_sections fk_mod_gl_data_sec_mm; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.modem_glider_data_sections
    ADD CONSTRAINT fk_mod_gl_data_sec_mm FOREIGN KEY (modem_mooring_id) REFERENCES public.modem_moorings(id);


--
-- Name: modem_request_submissions fk_mod_req_sub_gl; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.modem_request_submissions
    ADD CONSTRAINT fk_mod_req_sub_gl FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: modem_request_submissions fk_mod_req_sub_mm; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.modem_request_submissions
    ADD CONSTRAINT fk_mod_req_sub_mm FOREIGN KEY (modem_mooring_id) REFERENCES public.modem_moorings(id);


--
-- Name: mission_plan_assignments fk_mpa_deployment; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_plan_assignments
    ADD CONSTRAINT fk_mpa_deployment FOREIGN KEY (deployment_id) REFERENCES public.glider_deployments(id);


--
-- Name: mission_plan_assignments fk_mpa_plan; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_plan_assignments
    ADD CONSTRAINT fk_mpa_plan FOREIGN KEY (mission_plan_id) REFERENCES public.mission_plans(id);


--
-- Name: mission_plan_assignments fk_mpa_umf; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.mission_plan_assignments
    ADD CONSTRAINT fk_mpa_umf FOREIGN KEY (used_mission_file_id) REFERENCES public.used_mission_files(id);


--
-- Name: no_comms_sprs fk_nc_sprs_sp; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.no_comms_sprs
    ADD CONSTRAINT fk_nc_sprs_sp FOREIGN KEY (surface_plan_id) REFERENCES public.surface_plans(id);


--
-- Name: non_ud_pt_dvds fk_non_ud_pt_dvds_clr_sensor_type; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.non_ud_pt_dvds
    ADD CONSTRAINT fk_non_ud_pt_dvds_clr_sensor_type FOREIGN KEY (color_sensor_type_id) REFERENCES public.sensor_types(id);


--
-- Name: non_ud_pt_dvds fk_non_ud_pt_dvds_plot_type; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.non_ud_pt_dvds
    ADD CONSTRAINT fk_non_ud_pt_dvds_plot_type FOREIGN KEY (non_ud_pt_id) REFERENCES public.non_ud_plot_types(id);


--
-- Name: non_ud_pt_dvds fk_non_ud_pt_dvds_sensor_type; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.non_ud_pt_dvds
    ADD CONSTRAINT fk_non_ud_pt_dvds_sensor_type FOREIGN KEY (sensor_type_id) REFERENCES public.sensor_types(id);


--
-- Name: non_ud_pt_y_axes fk_non_ud_pt_y_axes_plot_type; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.non_ud_pt_y_axes
    ADD CONSTRAINT fk_non_ud_pt_y_axes_plot_type FOREIGN KEY (non_ud_pt_id) REFERENCES public.non_ud_plot_types(id);


--
-- Name: out_of_band_abort_alerts fk_out_of_band_abort_alerts_glider_deployment; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.out_of_band_abort_alerts
    ADD CONSTRAINT fk_out_of_band_abort_alerts_glider_deployment FOREIGN KEY (glider_deployment_id) REFERENCES public.glider_deployments(id);


--
-- Name: surface_event_errors_alerts fk_ov37jlyavyvrhkmwu7c7g0ode; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.surface_event_errors_alerts
    ADD CONSTRAINT fk_ov37jlyavyvrhkmwu7c7g0ode FOREIGN KEY (surface_event_id) REFERENCES public.surface_events(id);


--
-- Name: deployment_log_notes fk_own4emsnocmdelu0nhn29656; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.deployment_log_notes
    ADD CONSTRAINT fk_own4emsnocmdelu0nhn29656 FOREIGN KEY (deployment_id) REFERENCES public.glider_deployments(id);


--
-- Name: dock_server_connections fk_p5upatqsglycopno42y7d616; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.dock_server_connections
    ADD CONSTRAINT fk_p5upatqsglycopno42y7d616 FOREIGN KEY (deployment_id) REFERENCES public.glider_deployments(id);


--
-- Name: planned_waypoints fk_planned_waypoints_wp; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.planned_waypoints
    ADD CONSTRAINT fk_planned_waypoints_wp FOREIGN KEY (waypoint_plan_id) REFERENCES public.waypoint_plans(id);


--
-- Name: progress_of_assigned_waypoint_plans fk_poawp_deployment; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.progress_of_assigned_waypoint_plans
    ADD CONSTRAINT fk_poawp_deployment FOREIGN KEY (deployment_id) REFERENCES public.glider_deployments(id);


--
-- Name: progress_of_assigned_waypoint_plans fk_poawp_wp; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.progress_of_assigned_waypoint_plans
    ADD CONSTRAINT fk_poawp_wp FOREIGN KEY (waypoint_plan_id) REFERENCES public.waypoint_plans(id);


--
-- Name: port_command_submissions fk_port_command_submissions_connection; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.port_command_submissions
    ADD CONSTRAINT fk_port_command_submissions_connection FOREIGN KEY (dock_server_connection_id) REFERENCES public.dock_server_connections(id);


--
-- Name: pri_surface_plan_rule_fingerprints fk_pri_spr_fingerprints_dmpf; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pri_surface_plan_rule_fingerprints
    ADD CONSTRAINT fk_pri_spr_fingerprints_dmpf FOREIGN KEY (dmp_fingerprint_record_id) REFERENCES public.dep_miss_plan_fingerprints(id);


--
-- Name: prioritizable_sprs fk_prioritizable_sprs_sp; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.prioritizable_sprs
    ADD CONSTRAINT fk_prioritizable_sprs_sp FOREIGN KEY (surface_plan_id) REFERENCES public.surface_plans(id);


--
-- Name: processed_sensor_data_files fk_processed_sensor_data_files_glider; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.processed_sensor_data_files
    ADD CONSTRAINT fk_processed_sensor_data_files_glider FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: processed_sensor_data_files fk_processed_sensor_data_files_sdf; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.processed_sensor_data_files
    ADD CONSTRAINT fk_processed_sensor_data_files_sdf FOREIGN KEY (sensor_data_file_id) REFERENCES public.sensor_data_files(id);


--
-- Name: project_selection_settings fk_project_selection_settings_project; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.project_selection_settings
    ADD CONSTRAINT fk_project_selection_settings_project FOREIGN KEY (project_id) REFERENCES public.projects(id);


--
-- Name: project_selection_settings fk_project_selection_settings_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.project_selection_settings
    ADD CONSTRAINT fk_project_selection_settings_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: planned_waypoint_fingerprints fk_pw_fingerprints_dmpf; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.planned_waypoint_fingerprints
    ADD CONSTRAINT fk_pw_fingerprints_dmpf FOREIGN KEY (dmp_fingerprint_record_id) REFERENCES public.dep_miss_plan_fingerprints(id);


--
-- Name: restricted_glider_access_records fk_rga_glider; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.restricted_glider_access_records
    ADD CONSTRAINT fk_rga_glider FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: restricted_glider_access_records fk_rga_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.restricted_glider_access_records
    ADD CONSTRAINT fk_rga_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: sampling_plan_rule_fingerprints fk_samp_pr_fingerprints_dmpf; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sampling_plan_rule_fingerprints
    ADD CONSTRAINT fk_samp_pr_fingerprints_dmpf FOREIGN KEY (dmp_fingerprint_record_id) REFERENCES public.dep_miss_plan_fingerprints(id);


--
-- Name: sampling_plan_rule_fingerprints fk_samp_pr_fingerprints_sst; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sampling_plan_rule_fingerprints
    ADD CONSTRAINT fk_samp_pr_fingerprints_sst FOREIGN KEY (sampling_sensor_type_id) REFERENCES public.sampling_sensor_types(id);


--
-- Name: sampling_plan_rules fk_sampling_plan_rules_sp; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sampling_plan_rules
    ADD CONSTRAINT fk_sampling_plan_rules_sp FOREIGN KEY (sampling_plan_id) REFERENCES public.sampling_plans(id);


--
-- Name: sampling_plan_rules fk_sampling_plan_rules_sst; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sampling_plan_rules
    ADD CONSTRAINT fk_sampling_plan_rules_sst FOREIGN KEY (sampling_sensor_type_id) REFERENCES public.sampling_sensor_types(id);


--
-- Name: sampling_plans fk_sampling_plans_group; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sampling_plans
    ADD CONSTRAINT fk_sampling_plans_group FOREIGN KEY (group_id) REFERENCES public.groups(id);


--
-- Name: sci_dtpr_fingerprints fk_sci_dtpr_fingerprints_dmpf; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sci_dtpr_fingerprints
    ADD CONSTRAINT fk_sci_dtpr_fingerprints_dmpf FOREIGN KEY (dmp_fingerprint_record_id) REFERENCES public.dep_miss_plan_fingerprints(id);


--
-- Name: sci_dtpr_fingerprints fk_sci_dtpr_fingerprints_st; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sci_dtpr_fingerprints
    ADD CONSTRAINT fk_sci_dtpr_fingerprints_st FOREIGN KEY (sensor_type_id) REFERENCES public.sensor_types(id);


--
-- Name: script_file_uploads fk_script_file_uploads_group; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.script_file_uploads
    ADD CONSTRAINT fk_script_file_uploads_group FOREIGN KEY (group_id) REFERENCES public.groups(id);


--
-- Name: sensor_data_file_samples fk_sdfs_sdf; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sensor_data_file_samples
    ADD CONSTRAINT fk_sdfs_sdf FOREIGN KEY (sensor_data_file_id) REFERENCES public.sensor_data_files(id);


--
-- Name: glider_science_data_plot_generation_records fk_sdpgr_glider; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_science_data_plot_generation_records
    ADD CONSTRAINT fk_sdpgr_glider FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: glider_science_data_plot_generation_settings fk_sdpgs_glider; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.glider_science_data_plot_generation_settings
    ADD CONSTRAINT fk_sdpgs_glider FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: sensor_data_file_samples fk_sensor_data_file_samples_glider; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sensor_data_file_samples
    ADD CONSTRAINT fk_sensor_data_file_samples_glider FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: sensor_data_file_samples fk_sensor_data_file_samples_sensor_type; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sensor_data_file_samples
    ADD CONSTRAINT fk_sensor_data_file_samples_sensor_type FOREIGN KEY (sensor_type_id) REFERENCES public.sensor_types(id);


--
-- Name: sensor_data_files fk_sensor_data_files_glider; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sensor_data_files
    ADD CONSTRAINT fk_sensor_data_files_glider FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: group_specific_surface_sensor_threshold_settings fk_sgufw2npcxdco76eh2wcpm9h2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_specific_surface_sensor_threshold_settings
    ADD CONSTRAINT fk_sgufw2npcxdco76eh2wcpm9h2 FOREIGN KEY (surface_sensor_type_id) REFERENCES public.sensor_types(id);


--
-- Name: show_depth_averaged_current_vectors_settings fk_show_dep_ave_curr_vect_settings_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.show_depth_averaged_current_vectors_settings
    ADD CONSTRAINT fk_show_dep_ave_curr_vect_settings_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: show_latest_glider_position_settings fk_show_latest_glider_position_settings_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.show_latest_glider_position_settings
    ADD CONSTRAINT fk_show_latest_glider_position_settings_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: show_main_menu_bar_settings fk_show_main_menu_bar_settings_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.show_main_menu_bar_settings
    ADD CONSTRAINT fk_show_main_menu_bar_settings_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: show_surface_movements_settings fk_show_surface_movements_settings_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.show_surface_movements_settings
    ADD CONSTRAINT fk_show_surface_movements_settings_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: surface_events fk_sn07oounstiucw7sfqc3dcwsk; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.surface_events
    ADD CONSTRAINT fk_sn07oounstiucw7sfqc3dcwsk FOREIGN KEY (mission_execution_segment_id) REFERENCES public.mission_execution_segments(id);


--
-- Name: sampling_sensor_types fk_sst_start_sensor_type; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sampling_sensor_types
    ADD CONSTRAINT fk_sst_start_sensor_type FOREIGN KEY (start_sensor_type_id) REFERENCES public.sensor_types(id);


--
-- Name: shared_user_kmls fk_suk_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.shared_user_kmls
    ADD CONSTRAINT fk_suk_user FOREIGN KEY (shared_to_user_id) REFERENCES public.users(id);


--
-- Name: shared_user_kmls fk_suk_user_kml; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.shared_user_kmls
    ADD CONSTRAINT fk_suk_user_kml FOREIGN KEY (user_kml_id) REFERENCES public.user_kmls(id);


--
-- Name: shared_user_markers fk_sum_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.shared_user_markers
    ADD CONSTRAINT fk_sum_user FOREIGN KEY (shared_to_user_id) REFERENCES public.users(id);


--
-- Name: shared_user_markers fk_sum_user_marker; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.shared_user_markers
    ADD CONSTRAINT fk_sum_user_marker FOREIGN KEY (user_marker_id) REFERENCES public.user_markers(id);


--
-- Name: surface_movements fk_surface_movements_connection; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.surface_movements
    ADD CONSTRAINT fk_surface_movements_connection FOREIGN KEY (dock_server_connection_id) REFERENCES public.dock_server_connections(id);


--
-- Name: surface_plans fk_surface_plans_group; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.surface_plans
    ADD CONSTRAINT fk_surface_plans_group FOREIGN KEY (group_id) REFERENCES public.groups(id);


--
-- Name: surface_sensor_samples fk_surface_sensor_samples_dock_server_connection; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.surface_sensor_samples
    ADD CONSTRAINT fk_surface_sensor_samples_dock_server_connection FOREIGN KEY (dock_server_connection_id) REFERENCES public.dock_server_connections(id);


--
-- Name: group_specific_surface_sensor_threshold_settings fk_t04cn4rrw99nh2ujs29n28gw; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.group_specific_surface_sensor_threshold_settings
    ADD CONSTRAINT fk_t04cn4rrw99nh2ujs29n28gw FOREIGN KEY (group_id) REFERENCES public.groups(id);


--
-- Name: transmitted_glider_file_archives fk_tgfa_glider; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.transmitted_glider_file_archives
    ADD CONSTRAINT fk_tgfa_glider FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: user_glider_sp_audio_ev_settings fk_u_glider_saes_glider; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_glider_sp_audio_ev_settings
    ADD CONSTRAINT fk_u_glider_saes_glider FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: user_glider_sp_audio_ev_settings fk_u_glider_saes_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_glider_sp_audio_ev_settings
    ADD CONSTRAINT fk_u_glider_saes_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: user_group_sp_audio_ev_settings fk_u_group_saes_group; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_group_sp_audio_ev_settings
    ADD CONSTRAINT fk_u_group_saes_group FOREIGN KEY (group_id) REFERENCES public.groups(id);


--
-- Name: user_group_sp_audio_ev_settings fk_u_group_saes_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_group_sp_audio_ev_settings
    ADD CONSTRAINT fk_u_group_saes_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: ud_pt_dvds fk_ud_pt_dvds_clr_sensor_type; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ud_pt_dvds
    ADD CONSTRAINT fk_ud_pt_dvds_clr_sensor_type FOREIGN KEY (color_sensor_type_id) REFERENCES public.sensor_types(id);


--
-- Name: ud_pt_dvds fk_ud_pt_dvds_plot_type; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ud_pt_dvds
    ADD CONSTRAINT fk_ud_pt_dvds_plot_type FOREIGN KEY (ud_pt_id) REFERENCES public.ud_plot_types(id);


--
-- Name: ud_pt_dvds fk_ud_pt_dvds_sensor_type; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ud_pt_dvds
    ADD CONSTRAINT fk_ud_pt_dvds_sensor_type FOREIGN KEY (sensor_type_id) REFERENCES public.sensor_types(id);


--
-- Name: ud_plot_types fk_ud_pt_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ud_plot_types
    ADD CONSTRAINT fk_ud_pt_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: ud_pt_y_axes fk_ud_pt_y_axes_plot_type; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ud_pt_y_axes
    ADD CONSTRAINT fk_ud_pt_y_axes_plot_type FOREIGN KEY (ud_pt_id) REFERENCES public.ud_plot_types(id);


--
-- Name: user_group_role_associations fk_ugr_associations_group; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_group_role_associations
    ADD CONSTRAINT fk_ugr_associations_group FOREIGN KEY (group_id) REFERENCES public.groups(id);


--
-- Name: user_group_role_associations fk_ugr_associations_role; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_group_role_associations
    ADD CONSTRAINT fk_ugr_associations_role FOREIGN KEY (role_id) REFERENCES public.roles(role_id);


--
-- Name: user_group_role_associations fk_ugr_associations_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_group_role_associations
    ADD CONSTRAINT fk_ugr_associations_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: user_glider_terminal_time_records fk_ugttr_glider; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_glider_terminal_time_records
    ADD CONSTRAINT fk_ugttr_glider FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: user_glider_terminal_time_records fk_ugttr_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_glider_terminal_time_records
    ADD CONSTRAINT fk_ugttr_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: used_mission_files fk_umf_glider; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.used_mission_files
    ADD CONSTRAINT fk_umf_glider FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: user_map_tile_layer_setting_share_offerings fk_umtlsso_stu; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_map_tile_layer_setting_share_offerings
    ADD CONSTRAINT fk_umtlsso_stu FOREIGN KEY (shared_to_user_id) REFERENCES public.users(id);


--
-- Name: user_map_tile_layer_setting_share_offerings fk_umtlsso_umtls; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_map_tile_layer_setting_share_offerings
    ADD CONSTRAINT fk_umtlsso_umtls FOREIGN KEY (umtls_id) REFERENCES public.user_map_tile_layer_settings(id);


--
-- Name: unseen_deployment_log_notes fk_unseen_deployment_log_notes_note; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.unseen_deployment_log_notes
    ADD CONSTRAINT fk_unseen_deployment_log_notes_note FOREIGN KEY (deployment_log_note_id) REFERENCES public.deployment_log_notes(id);


--
-- Name: unseen_deployment_log_notes fk_unseen_deployment_log_notes_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.unseen_deployment_log_notes
    ADD CONSTRAINT fk_unseen_deployment_log_notes_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: unprocessed_sensor_data_files fk_usdf_glider; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.unprocessed_sensor_data_files
    ADD CONSTRAINT fk_usdf_glider FOREIGN KEY (glider_id) REFERENCES public.gliders(id);


--
-- Name: unprocessed_sensor_data_files fk_usdf_mcfa; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.unprocessed_sensor_data_files
    ADD CONSTRAINT fk_usdf_mcfa FOREIGN KEY (mcfa_id) REFERENCES public.missing_cache_file_alerts(id);


--
-- Name: user_kmls fk_user_kml_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_kmls
    ADD CONSTRAINT fk_user_kml_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: user_layer_style_settings fk_user_layer_style_settings_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_layer_style_settings
    ADD CONSTRAINT fk_user_layer_style_settings_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: user_markers fk_user_marker_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_markers
    ADD CONSTRAINT fk_user_marker_user FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: user_sensor_plot_type_share_offerings fk_usptso_udpt; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_sensor_plot_type_share_offerings
    ADD CONSTRAINT fk_usptso_udpt FOREIGN KEY (udpt_id) REFERENCES public.ud_plot_types(id);


--
-- Name: user_sensor_plot_type_share_offerings fk_usptso_user; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_sensor_plot_type_share_offerings
    ADD CONSTRAINT fk_usptso_user FOREIGN KEY (shared_to_user_id) REFERENCES public.users(id);


--
-- Name: user_wms_layer_setting_share_offerings fk_uwlsso_stu; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_wms_layer_setting_share_offerings
    ADD CONSTRAINT fk_uwlsso_stu FOREIGN KEY (shared_to_user_id) REFERENCES public.users(id);


--
-- Name: user_wms_layer_setting_share_offerings fk_uwlsso_uwls; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_wms_layer_setting_share_offerings
    ADD CONSTRAINT fk_uwlsso_uwls FOREIGN KEY (uwls_id) REFERENCES public.user_wms_layer_settings(id);


--
-- Name: waypoint_plans fk_waypoint_plans_group; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.waypoint_plans
    ADD CONSTRAINT fk_waypoint_plans_group FOREIGN KEY (group_id) REFERENCES public.groups(id);


--
-- Name: yo_plans fk_yo_plans_group; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.yo_plans
    ADD CONSTRAINT fk_yo_plans_group FOREIGN KEY (group_id) REFERENCES public.groups(id);


--
-- Name: zmodem_transfers fk_zmodem_transfers_connection; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.zmodem_transfers
    ADD CONSTRAINT fk_zmodem_transfers_connection FOREIGN KEY (dock_server_connection_id) REFERENCES public.dock_server_connections(id);


--
-- PostgreSQL database dump complete
--

