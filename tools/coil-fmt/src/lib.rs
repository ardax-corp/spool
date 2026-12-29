//! `coil fmt`: lays out `.coil` sources ([`layout`]) and, with `--fix`,
//! rewrites longhand code into the construct Coil has for it ([`idiom`]).
pub mod idiom;
pub mod layout;

pub use layout::format_source;
