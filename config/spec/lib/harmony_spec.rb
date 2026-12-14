# frozen_string_literal: true

require "harmony"

# The items are built in each example, which the harness removes again afterwards, so the rules here don't depend on
# any room's items.
RSpec.describe Harmony do
  let(:activity) { items["HarmonyTest_Activity"] }
  let(:tv) { items["HarmonyTest_TV_Switch"] }
  let(:music) { items["HarmonyTest_Music_Switch"] }

  before do
    items.build do
      string_item "HarmonyTest_Activity"
      switch_item "HarmonyTest_TV_Switch", autoupdate: false
      switch_item "HarmonyTest_Music_Switch", autoupdate: false
    end
    allow(activity).to receive(:command)
    described_class.rules("test", activity, { tv => "Watch TV", music => "Listen to Music" })
  end

  describe "the switch rule" do
    it "starts the activity when its switch is commanded on" do
      tv.command(ON)

      expect(activity).to have_received(:command).with("Watch TV")
    end

    it "powers off when the switch of the running activity is commanded off" do
      activity.update("Watch TV")
      tv.command(OFF)

      expect(activity).to have_received(:command).with("PowerOff")
    end

    it "leaves a different running activity alone when a switch is commanded off" do
      activity.update("Watch TV")
      music.command(OFF)

      expect(activity).not_to have_received(:command)
    end
  end

  describe "the activity rule" do
    it "turns on the switch of the activity that started" do
      activity.update("Listen to Music")

      expect(music).to be_on
    end

    it "turns off the switch of the activity that was replaced" do
      activity.update("Watch TV")
      activity.update("Listen to Music")

      expect(tv).to be_off
    end

    it "turns the switches off when the system powers off" do
      activity.update("Watch TV")
      activity.update("PowerOff")

      expect(tv).to be_off
    end
  end

  it "names the rules after the room" do
    expect(rule_named("test: start or stop a harmony activity from its switch")).to be_a(OpenHAB::Core::Rules::Rule)
  end
end
