# frozen_string_literal: true

require "forwardable"

# The AWTRIX NG clocks (Office and Bedroom). Rules describe a notification or an indicator once, with plain colors, and
# every clock shows it.
module Awtrix
  INDICATORS = {
    ::Garage_LargeDoor => 1,
    ::Garage_SmallDoor => 2,
    ::House_Perimeter_Contacts => 3
  }.freeze

  # Plain [r, g, b] arrays; Clock converts them to what the binding wants.
  module Color
    RED = [255, 0, 0].freeze
    GREEN = [0, 255, 0].freeze
    BLUE = [0, 0, 255].freeze
    YELLOW = [255, 255, 0].freeze
    WHITE = [255, 255, 255].freeze
  end

  # One clock, through the `mqtt.awtrixlight` actions. The binding takes indicator colors as Java int arrays, and a
  # single params map for notifications in which colors are hex strings.
  class Clock
    extend Forwardable

    def_delegators :@actions, :activate_indicator, :blink_indicator, :deactivate_indicator, :dismiss_named_notifications

    def self.actions(thing)
      thing.actions("mqtt.awtrixlight")
    end

    def self.bedroom_clock
      @bedroom_clock ||= new(::Bedroom_AwtrixClock_Power.thing)
    end

    def self.office_clock
      @office_clock ||= new(::Office_AwtrixClock_Power.thing)
    end

    def initialize(thing)
      @actions = Clock.actions(thing)
    end

    def show_custom_notification(message:, icon:, case_insensitive: false, color: nil, name: nil)
      # The binding rejects the whole notification if it contains a key it doesn't know
      params = { "text" => message, "icon" => icon, "wakeup" => true, "stack" => true, "textCase" => "asTyped" }
      params.delete("textCase") if case_insensitive
      params["textColor"] = hex_color(color) if color
      params["name"] = name if name

      @actions.show_custom_notification(params)
    end

    # Set the color of an indicator, or deactivate it if color is nil
    def set_indicator_color(indicator, color, blink: false)
      if color
        if blink
          blink_indicator(indicator, java_color(color), 500)
        else
          activate_indicator(indicator, java_color(color))
        end
      else
        deactivate_indicator(indicator)
      end
    end

    private

    def java_color(color)
      color.to_java(Java::int)
    end

    def hex_color(color)
      red, green, blue = color
      format("#%<red>02X%<green>02X%<blue>02X", red:, green:, blue:)
    end
  end

  # Forwards each call to every clock, with the same interface as a single clock.
  class ClockGroup
    def initialize(clocks)
      @clocks = clocks
    end

    def show_custom_notification(...)
      @clocks.each { |clock| clock.show_custom_notification(...) }
    end

    def set_indicator_color(...)
      @clocks.each { |clock| clock.set_indicator_color(...) }
    end
  end

  def self.all_clocks
    @all_clocks ||= ClockGroup.new([Clock.office_clock, Clock.bedroom_clock])
  end
end
