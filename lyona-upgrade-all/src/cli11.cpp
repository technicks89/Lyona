// lyona-upgrade-all: CLI11's definitions, compiled once (#580; see cli.hpp).
// Every part in one file, as CLI11's own precompiled build does it: the parts
// use each other's templates, so splitting them could fail to link with
// another CLI11 version. Each part only where this CLI11 has it: the set
// differs between versions, and one too old for CLI11_COMPILE keeps its
// definitions in the headers.
#include "cli.hpp"

#if __has_include(<CLI/impl/App_inl.hpp>)
#include <CLI/impl/App_inl.hpp>
#endif
#if __has_include(<CLI/impl/Argv_inl.hpp>)
#include <CLI/impl/Argv_inl.hpp>
#endif
#if __has_include(<CLI/impl/Config_inl.hpp>)
#include <CLI/impl/Config_inl.hpp>
#endif
#if __has_include(<CLI/impl/Encoding_inl.hpp>)
#include <CLI/impl/Encoding_inl.hpp>
#endif
#if __has_include(<CLI/impl/ExtraValidators_inl.hpp>)
#include <CLI/impl/ExtraValidators_inl.hpp>
#endif
#if __has_include(<CLI/impl/Formatter_inl.hpp>)
#include <CLI/impl/Formatter_inl.hpp>
#endif
#if __has_include(<CLI/impl/Option_inl.hpp>)
#include <CLI/impl/Option_inl.hpp>
#endif
#if __has_include(<CLI/impl/Split_inl.hpp>)
#include <CLI/impl/Split_inl.hpp>
#endif
#if __has_include(<CLI/impl/StringTools_inl.hpp>)
#include <CLI/impl/StringTools_inl.hpp>
#endif
#if __has_include(<CLI/impl/TypeTools_inl.hpp>)
#include <CLI/impl/TypeTools_inl.hpp>
#endif
#if __has_include(<CLI/impl/Validators_inl.hpp>)
#include <CLI/impl/Validators_inl.hpp>
#endif
