# Apply the reviewed MIDI-bus changes to the pinned clap-wrapper checkout.
# Exact, uniqueness-checked source replacements avoid zero-context patch failures on Windows.

function(scemu_replace_once variable old_text new_text description)
  set(_source "${${variable}}")
  string(FIND "${_source}" "${old_text}" _at)
  if(_at EQUAL -1)
    string(FIND "${_source}" "${new_text}" _already)
    if(NOT _already EQUAL -1)
      set(${variable} "${_source}" PARENT_SCOPE)
      return()
    endif()
    message(FATAL_ERROR "clap-wrapper patch anchor not found: ${description}")
  endif()
  string(LENGTH "${old_text}" _old_length)
  math(EXPR _after "${_at} + ${_old_length}")
  string(SUBSTRING "${_source}" 0 ${_at} _before)
  string(SUBSTRING "${_source}" ${_after} -1 _after_text)
  string(FIND "${_after_text}" "${old_text}" _duplicate)
  if(NOT _duplicate EQUAL -1)
    message(FATAL_ERROR "clap-wrapper patch anchor is ambiguous: ${description}")
  endif()
  set(_updated "${_before}${new_text}${_after_text}")
  set(${variable} "${_updated}" PARENT_SCOPE)
endfunction()

function(scemu_replace_all variable old_text new_text description)
  set(_source "${${variable}}")
  string(FIND "${_source}" "${old_text}" _at)
  if(_at EQUAL -1)
    string(FIND "${_source}" "${new_text}" _already)
    if(NOT _already EQUAL -1)
      set(${variable} "${_source}" PARENT_SCOPE)
      return()
    endif()
    message(FATAL_ERROR "clap-wrapper patch anchor not found: ${description}")
  endif()
  string(REPLACE "${old_text}" "${new_text}" _updated "${_source}")
  set(${variable} "${_updated}" PARENT_SCOPE)
endfunction()

set(_root "${scemu_clap_wrapper_SOURCE_DIR}")

# ---- Timestamped MIDI controller automation and physical port mapping ----
set(_file "${_root}/src/detail/vst3/process.cpp")
file(READ "${_file}" _process)
scemu_replace_once(_process [=[
          auto nums = k->getPointCount();

          Vst::ParamValue value;
          int32 offset;
          if (k->getPoint(nums - 1, offset, value) == kResultOk)
          {
            // create MIDI event
            clap_multi_event_t n;
            n.param.header.type = CLAP_EVENT_MIDI;
            n.param.header.flags = 0;
            n.param.header.space_id = CLAP_CORE_EVENT_SPACE_ID;
            n.param.header.time = offset;
            n.param.header.size = sizeof(clap_event_midi_t);
            n.midi.port_index = 0;

            switch (param->controller)
            {
              case Vst::ControllerNumbers::kAfterTouch:
                n.midi.data[0] = 0xD0 | param->channel;
                n.midi.data[1] = param->asClapValue(value);
                n.midi.data[2] = 0;
                break;
              case Vst::ControllerNumbers::kPitchBend:
              {
                auto val = (uint16_t)param->asClapValue(value);
                n.midi.data[0] = 0xE0 | param->channel;  // $Ec
                n.midi.data[1] = (val & 0x7F);           // LSB
                n.midi.data[2] = (val >> 7) & 0x7F;      // MSB
              }
              break;
              case Vst::ControllerNumbers::kCtrlProgramChange:
              {
                auto val = (uint16_t)param->asClapValue(value);
                n.midi.data[0] = 0xC0 | param->channel;  // $Cc
                n.midi.data[1] = (val & 0x7F);           // only one byte
                n.midi.data[2] = 0;
              }
              break;
              default:
                n.midi.data[0] = 0xB0 | param->channel;
                n.midi.data[1] = param->controller;
                n.midi.data[2] = param->asClapValue(value);
                break;
            }

            _eventindices.push_back(_events.size());
            _events.push_back(n);
          }
]=] [=[
          auto nums = k->getPointCount();

          for (decltype(nums) point = 0; point < nums; ++point)
          {
            Vst::ParamValue value;
            int32 offset;
            if (k->getPoint(point, offset, value) == kResultOk)
            {
              // create MIDI event
              clap_multi_event_t n;
              n.param.header.type = CLAP_EVENT_MIDI;
              n.param.header.flags = 0;
              n.param.header.space_id = CLAP_CORE_EVENT_SPACE_ID;
              n.param.header.time = offset;
              n.param.header.size = sizeof(clap_event_midi_t);
              n.midi.port_index = param->bus;

              switch (param->controller)
              {
                case Vst::ControllerNumbers::kAfterTouch:
                  n.midi.data[0] = 0xD0 | param->channel;
                  n.midi.data[1] = param->asClapValue(value);
                  n.midi.data[2] = 0;
                  break;
                case Vst::ControllerNumbers::kPitchBend:
                {
                  auto val = (uint16_t)param->asClapValue(value);
                  n.midi.data[0] = 0xE0 | param->channel;  // $Ec
                  n.midi.data[1] = (val & 0x7F);           // LSB
                  n.midi.data[2] = (val >> 7) & 0x7F;      // MSB
                }
                break;
                case Vst::ControllerNumbers::kCtrlProgramChange:
                {
                  auto val = (uint16_t)param->asClapValue(value);
                  n.midi.data[0] = 0xC0 | param->channel;  // $Cc
                  n.midi.data[1] = (val & 0x7F);           // only one byte
                  n.midi.data[2] = 0;
                }
                break;
                default:
                  n.midi.data[0] = 0xB0 | param->channel;
                  n.midi.data[1] = param->controller;
                  n.midi.data[2] = param->asClapValue(value);
                  break;
              }

              _eventindices.push_back(_events.size());
              _events.push_back(n);
            }
          }
]=] "forward all timestamped VST3 controller points")
scemu_replace_all(_process "n.note.port_index = 0;"
  "n.note.port_index = static_cast<int16_t>(vstevent.busIndex);"
  "map VST3 note input buses")
scemu_replace_once(_process "n.noteexpression.port_index = 0;"
  "n.noteexpression.port_index = static_cast<int16_t>(vstevent.busIndex);"
  "map VST3 tuning-expression input bus")
scemu_replace_all(_process "n.sysex.port_index = 0;"
  "n.sysex.port_index = static_cast<uint16_t>(vstevent.busIndex);"
  "map VST3 SysEx input buses")
scemu_replace_once(_process "n.midi.port_index = 0;"
  "n.midi.port_index = static_cast<uint16_t>(vstevent.busIndex);"
  "map VST3 poly-pressure input bus")
scemu_replace_all(_process "oe.busIndex = 0;  // FIXME - multi-out midi still needs work"
  "oe.busIndex = nevt->port_index;"
  "map CLAP note output buses")
scemu_replace_once(_process [=[
      Steinberg::Vst::Event oe{};
      oe.busIndex = 0;
      oe.sampleOffset = mevt->header.time;
]=] [=[
      Steinberg::Vst::Event oe{};
      oe.busIndex = mevt->port_index;
      oe.sampleOffset = mevt->header.time;
]=] "map CLAP MIDI output bus")
scemu_replace_once(_process [=[
      Steinberg::Vst::Event oe{};
      oe.busIndex = 0;
      oe.sampleOffset = sevt->header.time;
]=] [=[
      Steinberg::Vst::Event oe{};
      oe.busIndex = sevt->port_index;
      oe.sampleOffset = sevt->header.time;
]=] "map CLAP SysEx output bus")
file(WRITE "${_file}" "${_process}")

# ---- Per-bus VST3 MIDI controller parameter identity ----
set(_file "${_root}/src/detail/vst3/parameter.h")
file(READ "${_file}" _parameter_h)
scemu_replace_once(_parameter_h [=[
  bool isMidi = false;
  bool isPreset = false;
  uint8_t channel = 0;
]=] [=[
  bool isMidi = false;
  bool isPreset = false;
  uint8_t bus = 0;
  uint8_t channel = 0;
]=] "store VST3 MIDI parameter input bus")
file(WRITE "${_file}" "${_parameter_h}")

set(_file "${_root}/src/detail/vst3/parameter.cpp")
file(READ "${_file}" _parameter_cpp)
scemu_replace_once(_parameter_cpp "Vst3Parameter::Vst3Parameter(const Steinberg::Vst::ParameterInfo &vst3info, uint8_t /*bus*/,"
  "Vst3Parameter::Vst3Parameter(const Steinberg::Vst::ParameterInfo &vst3info, uint8_t bus,"
  "accept MIDI bus in VST3 parameter constructor")
scemu_replace_once(_parameter_cpp [=[
  , isMidi(true)
  , channel(channel)
]=] [=[
  , isMidi(true)
  , bus(bus)
  , channel(channel)
]=] "initialize VST3 MIDI parameter bus")
file(WRITE "${_file}" "${_parameter_cpp}")

# ---- Per-input-bus controller IDs, units and MIDI mapping ----
set(_file "${_root}/src/wrapasvst3.h")
file(READ "${_file}" _wrapper_h)
scemu_replace_once(_wrapper_h [=[
  Vst::ParamID _IMidiMappingIDs[16][Vst::ControllerNumbers::kCountCtrlNumber] =
      {};  // 16 MappingIDs for 16 Channels
]=] [=[
  static constexpr uint32_t MAX_MIDI_INPUT_PORTS = 16;
  uint8_t _numMidiInputPorts = 0;
  Vst::ParamID _IMidiMappingIDs[MAX_MIDI_INPUT_PORTS][16][Vst::ControllerNumbers::kCountCtrlNumber] =
      {};  // per-port, per-channel controller mapping
]=] "expand MIDI mapping IDs to all input buses")
file(WRITE "${_file}" "${_wrapper_h}")

set(_file "${_root}/src/wrapasvst3.cpp")
file(READ "${_file}" _wrapper_cpp)
scemu_replace_once(_wrapper_cpp [=[
  // for my first Event bus and for MIDI channel 0 and for MIDI CC Volume only
  if (busIndex == 0)  // && channel == 0) // && midiControllerNumber == Vst::kCtrlVolume)
]=] [=[
  // Each MIDI input bus maps to its corresponding CLAP note port.
  if (busIndex >= 0 && busIndex < _numMidiInputPorts && channel >= 0 && channel < 16)
]=] "route IMidiMapping by input bus")
scemu_replace_once(_wrapper_cpp "_IMidiMappingIDs[channel][midiControllerNumber]"
  "_IMidiMappingIDs[busIndex][channel][midiControllerNumber]"
  "look up controller parameter ID by input bus")
scemu_replace_once(_wrapper_cpp [=[
    if (busIndex == 0)
    {
      if ((channel >= 0) && (channel < (Steinberg::int32)_MIDIUnits.size()))
      {
        unitId = _MIDIUnits[channel];
]=] [=[
    if (busIndex >= 0 && busIndex < _numMidiInputPorts &&
        channel >= 0 && channel < _numMidiChannels)
    {
      const auto unitIndex = static_cast<size_t>(busIndex) * _numMidiChannels + channel;
      if (unitIndex < _MIDIUnits.size())
      {
        unitId = _MIDIUnits[unitIndex];
]=] "map event bus and MIDI channel to VST3 unit")
scemu_replace_once(_wrapper_cpp [=[
  _useIMidiMapping = checkMIDIDialectSupport();

  _vst3specifics = (clap_plugin_as_vst3_t *)plugin->get_extension(plugin, CLAP_PLUGIN_AS_VST3);
]=] [=[
  _useIMidiMapping = checkMIDIDialectSupport();
  _numMidiInputPorts = 0;
  if (auto noteports = _plugin->_ext._noteports; noteports)
  {
    const auto count = noteports->count(plugin, true);
    for (uint32_t i = 0; i < count; ++i)
    {
      clap_note_port_info_t info;
      if (noteports->get(plugin, i, true, &info) &&
          (info.supported_dialects & CLAP_NOTE_DIALECT_MIDI) &&
          _numMidiInputPorts < MAX_MIDI_INPUT_PORTS)
        ++_numMidiInputPorts;
    }
  }

  _vst3specifics = (clap_plugin_as_vst3_t *)plugin->get_extension(plugin, CLAP_PLUGIN_AS_VST3);
]=] "count model MIDI input buses before building mappings")
scemu_replace_once(_wrapper_cpp [=[
    for (uint8_t channel = 0; channel < _numMidiChannels; channel++)
    {
      // the unit for that channel
]=] [=[
    for (uint8_t bus = 0; bus < _numMidiInputPorts; ++bus)
    {
      for (uint8_t channel = 0; channel < _numMidiChannels; channel++)
      {
      // the unit for that channel
]=] "create MIDI mapping units per input bus")
scemu_replace_once(_wrapper_cpp [=[auto name = fmt::format("MIDI Channel {}", channel + 1);]=]
  [=[auto name = fmt::format("MIDI Input {} / Channel {}", bus + 1, channel + 1);]=]
  "name MIDI mapping units by bus and channel")
scemu_replace_once(_wrapper_cpp "Vst3Parameter::create(0, channel, i, x)"
  "Vst3Parameter::create(bus, channel, i, x)"
  "create controller parameters for the current input bus")
scemu_replace_once(_wrapper_cpp "_IMidiMappingIDs[channel][i] = x++;"
  "_IMidiMappingIDs[bus][channel][i] = x++;"
  "store controller IDs for the current input bus")
scemu_replace_once(_wrapper_cpp
  "Vst3Parameter::create(0, channel, Vst::ControllerNumbers::kCtrlProgramChange, x)"
  "Vst3Parameter::create(bus, channel, Vst::ControllerNumbers::kCtrlProgramChange, x)"
  "create Program Change parameters for the current input bus")
scemu_replace_once(_wrapper_cpp [=[
        x++;
      }
    }
  }

  // setting up noteexpression
]=] [=[
        x++;
      }
      }
    }
  }

  // setting up noteexpression
]=] "close the per-bus MIDI unit loop")
file(WRITE "${_file}" "${_wrapper_cpp}")

message(STATUS "Applied checked per-port MIDI/SysEx and timestamped controller mapping to clap-wrapper")
