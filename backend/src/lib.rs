//! Nieve Veloz: backend de tiempos de vuelta en 3 capas.
//!
//! ```text
//!  presentation  ──►  business  ◄──  persistence
//!  (HTTP/JSON)       (reglas)        (PostgreSQL)
//! ```
//!
//! Las flechas muestran quién conoce a quién. `business` es el centro: define
//! el contrato (`RaceRepository`) y no conoce ni HTTP ni SQL. Gracias a eso
//! todas las reglas se prueban sin base de datos y sin servidor.

pub mod business;
pub mod persistence;
pub mod presentation;
