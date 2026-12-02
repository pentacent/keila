defmodule Keila.Contacts.DoubleOptInLimiterTest do
  use Keila.DataCase, async: true
  alias Keila.Contacts.DoubleOptInLimiter
  alias Keila.Projects

  @moduletag :double_opt_in
  @email "stewie@example.com"

  setup do
    _root = insert!(:group)
    user = insert!(:user)
    {:ok, project} = Projects.create_project(user.id, params(:project))

    %{project: project, form: insert!(:contacts_form, project_id: project.id)}
  end

  describe "sending_message_allowed?/2" do
    test "returns true for the second request of an email for a form", %{form: form} do
      insert_n!(:contacts_form_params, 2, fn _n -> %{form_id: form.id, email: @email} end)

      assert DoubleOptInLimiter.sending_message_allowed?(form.id, @email)
    end

    test "returns false for the third request of an email for a form", %{form: form} do
      insert_n!(:contacts_form_params, 3, fn _n -> %{form_id: form.id, email: @email} end)

      refute DoubleOptInLimiter.sending_message_allowed?(form.id, @email)
    end

    test "returns false if the email has requests for more than three forms",
         %{project: project, form: form} do
      forms = insert_n!(:contacts_form, 3, fn _n -> %{project_id: project.id} end)

      for form <- [form | forms] do
        insert!(:contacts_form_params, form_id: form.id, email: @email)
      end

      refute DoubleOptInLimiter.sending_message_allowed?(form.id, @email)
    end
  end
end
