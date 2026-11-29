class AddUserIdAndOccurredAtIndexToLearningHours < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :learning_hours, [:user_id, :occurred_at], algorithm: :concurrently
  end
end
