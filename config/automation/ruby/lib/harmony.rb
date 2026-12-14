# frozen_string_literal: true

# The activity-switch rules for one Harmony hub, used by family_room.rb and basement.rb. `activities` maps each switch
# item (autoupdate="false") to the activity label the hub reports in `activity_item`.
module Harmony
  POWER_OFF = "PowerOff"

  def self.rules(label, activity_item, activities)
    OpenHAB::DSL.rule "#{label}: start or stop a harmony activity from its switch" do
      received_command(*activities.keys)

      run do |event|
        activity = activities.fetch(event.item)

        if event.command.on?
          activity_item.command(activity)
        elsif activity_item.state == activity
          activity_item.command(POWER_OFF)
        end
      end
    end

    # The switches don't autoupdate, so this is the only thing that sets them, including when the remote changes the
    # activity
    OpenHAB::DSL.rule "#{label}: show the running harmony activity on its switch" do
      changed activity_item

      run { |event| activities.each { |switch, activity| switch.update(event.state == activity ? ::ON : ::OFF) } }
    end
  end
end
