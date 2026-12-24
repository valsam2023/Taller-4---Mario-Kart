-- Vueltas registradas. Una vuelta NO se modifica nunca: solo se inserta.
CREATE TABLE laps (
    id                UUID        PRIMARY KEY,   -- lo crea el celular; garantiza idempotencia
    pilot_id          TEXT        NOT NULL,
    track_id          TEXT        NOT NULL,
    -- Segunda defensa: la regla real vive en la capa de negocio (src/business).
    lap_ms            INTEGER     NOT NULL CHECK (lap_ms > 40000),
    recorded_at       TIMESTAMPTZ,               -- hora del celular, solo informativa
    server_updated_at TIMESTAMPTZ NOT NULL DEFAULT clock_timestamp()  -- hora del SERVIDOR
);

CREATE INDEX laps_track_pilot_best_idx ON laps (track_id, pilot_id, lap_ms);
CREATE INDEX laps_track_updated_idx    ON laps (track_id, server_updated_at);
